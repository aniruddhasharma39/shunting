/**
 * AWS LAMBDA FUNCTION: IoT Telemetry to PostgreSQL RDS Ingestion Handler
 * Runtime: Node.js 18.x or 20.x
 * 
 * AWS IoT Rule SQL:
 *   SELECT *, topic() as topic, timestamp() as msg_timestamp FROM 'devices/+/telemetry'
 *   (or SELECT * FROM 'devices/#' to capture status & telemetry)
 * 
 * Environment Variables in AWS Lambda:
 *   DB_HOST = safeshunt-db.c5oesqouwl70.ap-south-1.rds.amazonaws.com
 *   DB_NAME = safeshunt_db
 *   DB_USER = postgres
 *   DB_PASSWORD = ********
 *   DB_PORT = 5432
 */

const { Client } = require('pg');
let isHttpRequest = () => false;
let handleRead = null;
try {
  ({ isHttpRequest, handleRead } = require('./read_branch'));
} catch (_) {}

function splitDevicePrefix(deviceId) {
  const m = String(deviceId || '').match(/^(.*-)?(RX-\d+|TX-\d+|DE-\d+|LD-\d+)$/);
  return m ? { prefix: m[1] || '', base: m[2] } : { prefix: '', base: String(deviceId || '') };
}

function derivePairedDevice(deviceId, payload) {
  if (payload.paired_tx_id) return payload.paired_tx_id;
  if (payload.paired_rx_id) return payload.paired_rx_id;
  if (payload.paired_device) return payload.paired_device;

  const { prefix, base } = splitDevicePrefix(deviceId);
  const readings = payload.readings || {};
  const selectedTargetId = Number(readings.selected_target_id ?? payload.selected_target_id ?? 0);
  if (selectedTargetId > 0) {
    const targetNum = String(selectedTargetId).padStart(2, '0');
    if (base.startsWith('RX-') || base.startsWith('LD-')) {
      return `${prefix}TX-${targetNum}`;
    }
    return `${prefix}RX-${targetNum}`;
  }

  if (base.startsWith('TX-') || base.startsWith('DE-')) {
    return `${prefix}RX-${base.split('-')[1]}`;
  } else if (base.startsWith('RX-') || base.startsWith('LD-')) {
    return `${prefix}TX-${base.split('-')[1]}`;
  } else if (base.startsWith('TX')) {
    return `${prefix}${base.replace('TX', 'RX')}`;
  } else if (base.startsWith('RX')) {
    return `${prefix}${base.replace('RX', 'TX')}`;
  }
  return base.startsWith('RX') ? `${prefix}TX-01` : `${prefix}RX-01`;
}

function isPairingActive(event, distanceCm) {
  const diagnostics = event.diagnostics || {};
  const readings = event.readings || {};
  const selectedTargetId = Number(readings.selected_target_id ?? event.selected_target_id ?? 0);
  const hasExplicitPairing = Boolean(event.paired_tx_id || event.paired_rx_id || event.paired_device);
  const isTrustedPairEvent = event.event === 'PAIR_START';
  const isHardwarePaired =
    selectedTargetId > 0 &&
    (diagnostics.link_state === 'CONNECTED' || distanceCm != null);
  return hasExplicitPairing || isTrustedPairEvent || isHardwarePaired;
}

async function resolveDeviceId(client, rawDeviceId) {
  const { prefix, base } = splitDevicePrefix(rawDeviceId);
  if (!prefix) return rawDeviceId;
  try {
    const res = await client.query(
      'SELECT device_id FROM device_registry WHERE device_id = $1 OR device_id = $2 LIMIT 1',
      [rawDeviceId, base]
    );
    if (res.rows.length > 0) return res.rows[0].device_id;
  } catch (_) {}
  return base;
}

async function createLiveSession(client, { rxId, txId, distanceCm = null, initialPoint = null }) {
  let empName = null;
  let empIdNum = null;
  let yardId = null;
  let lineId = null;

  try {
    const activeAssignment = await client.query(`
      SELECT 
        d.yard_id, 
        d.assigned_line_id, 
        u.full_name, 
        u.employee_id
      FROM devices d
      LEFT JOIN device_assignments da ON d.id = da.device_id AND da.returned_at IS NULL
      LEFT JOIN users u ON da.employee_id = u.id
      WHERE d.device_code = $1 OR d.id::text = $1 OR d.device_code = $2
      ORDER BY da.issued_at DESC NULLS LAST LIMIT 1
    `, [rxId, txId]);

    if (activeAssignment.rows.length > 0) {
      yardId = activeAssignment.rows[0].yard_id;
      lineId = activeAssignment.rows[0].assigned_line_id;
      empName = activeAssignment.rows[0].full_name;
      empIdNum = activeAssignment.rows[0].employee_id;
    }
  } catch (err) {
    console.error('[Lambda] Failed to fetch Loco Pilot assignment:', err.message);
  }

  let sessionNum = 'S-UNKNOWN';
  try {
    const todayStr = new Date().toISOString().slice(0, 10).replace(/-/g, '');
    const countRes = await client.query(
      'SELECT COUNT(*) FROM shunting_sessions WHERE session_number LIKE $1',
      [`S-${todayStr}%`]
    );
    const count = parseInt(countRes.rows[0].count, 10) + 1;
    sessionNum = `S-${todayStr}${String(count).padStart(4, '0')}`;
  } catch (err) {
    console.error('[Lambda] Failed to generate session number:', err.message);
  }

  const trajectoryJson = initialPoint ? JSON.stringify([initialPoint]) : '[]';
  await client.query(`
    INSERT INTO shunting_sessions (
      session_number, session_code, ld_code, rx_device_id, de_code, tx_device_id,
      employee_name, employee_id_number, yard_id, line_id,
      session_start, start_time, session_status, status,
      final_distance_cm, final_placement_distance, minimum_distance,
      distance_trajectory, created_at, updated_at
    ) VALUES (
      $1, $1, $2, $2, $3, $3,
      $4, $5, $6, $7,
      NOW(), NOW(), 'LIVE', 'LIVE',
      $8::numeric, CASE WHEN $8::numeric IS NOT NULL THEN $8::numeric / 100.0 ELSE NULL END,
      CASE WHEN $8::numeric IS NOT NULL THEN $8::numeric / 100.0 ELSE NULL END,
      $9::jsonb, NOW(), NOW()
    )
  `, [sessionNum, rxId, txId, empName, empIdNum, yardId, lineId, distanceCm, trajectoryJson]);
  console.log(`[Lambda] Session Started: ${sessionNum} Paired: ${rxId} <--> ${txId} (Pilot: ${empName || 'Unassigned'})`);
}

exports.handler = async (event, context) => {
  // Tablet / browser calls arrive over the Function URL: serve them from the
  // read branch. AWS IoT Rule events fall through to the ingestion code below.
  if (isHttpRequest(event) && handleRead) return handleRead(event);

  console.log('Incoming AWS IoT Telemetry Event:', JSON.stringify(event, null, 2));

  // Extract Device ID
  let deviceId = event.deviceId || event.device_id || event.deviceCode || event.SerialNumber;
  const topic = event.topic || (deviceId ? `devices/${deviceId}/telemetry` : 'devices/unknown/telemetry');

  if (!deviceId && event.topic) {
    const parts = event.topic.split('/');
    if (parts.length >= 2 && parts[0] === 'devices') {
      deviceId = parts[1];
    }
  }

  if (!deviceId) {
    console.error('ERROR: No deviceId found in event or topic.');
    return { statusCode: 400, body: 'Missing deviceId' };
  }

  const rawDeviceId = deviceId;

  // Extract metrics
  const diagnostics = event.diagnostics || {};
  const readings = event.readings || {};

  const battery = diagnostics.battery_pct ?? event.battery_level ?? event.battery ?? null;
  const signal = diagnostics.gsm_rssi ?? event.signal_rssi ?? event.gsm_rssi ?? event.signal ?? null;
  const lat = event.latitude ?? event.lat ?? null;
  const lng = event.longitude ?? event.lng ?? null;

  let distanceCm = readings.distance_cm ?? event.distance_cm;
  if (distanceCm == null && event.distance != null) {
    try {
      distanceCm = Math.round(Number(event.distance) * 100);
    } catch (_) {
      distanceCm = null;
    }
  }

  const speedKmh = event.speed_kmh ?? event.speed ?? null;
  const productType = event.productType || event.product_type || (deviceId.startsWith('TX') ? 'TRANSMITTER' : 'RECEIVER');

  const client = new Client({
    host: process.env.DB_HOST || 'safeshunt-db.c5oesqouwl70.ap-south-1.rds.amazonaws.com',
    user: process.env.DB_USER || 'postgres',
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME || 'safeshunt_db',
    port: parseInt(process.env.DB_PORT || '5432', 10),
    ssl: { rejectUnauthorized: false }
  });

  try {
    await client.connect();

    deviceId = await resolveDeviceId(client, rawDeviceId);
    const { base: baseDeviceId } = splitDevicePrefix(deviceId);
    const resolvedProductType = event.productType || event.product_type || (baseDeviceId.startsWith('TX') ? 'TRANSMITTER' : 'RECEIVER');

    // 1. Insert Polling Log into device_telemetry
    const telemetryInsertSql = `
      INSERT INTO device_telemetry (
        device_id, topic, payload, battery_level, signal_rssi, latitude, longitude, distance_cm, speed_kmh, recorded_at
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, CURRENT_TIMESTAMP)
      RETURNING id, device_id, recorded_at;
    `;
    const res = await client.query(telemetryInsertSql, [
      deviceId,
      topic,
      JSON.stringify(event),
      battery,
      signal,
      lat,
      lng,
      distanceCm,
      speedKmh
    ]);

    console.log('Saved to device_telemetry with ID:', res.rows[0].id);

    // 2. Ensure device exists in device_registry and update last reading timestamp
    const registryUpsertSql = `
      INSERT INTO device_registry (
        device_id, device_name, serial_number, product_type, hardware_version, firmware_version, health_status, last_reading_timestamp, updated_at
      ) VALUES (
        $1, $1, $1, $2, '1.0', '1.0.0', 'ONLINE', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      )
      ON CONFLICT (device_id) DO UPDATE SET
        health_status = 'ONLINE',
        last_reading_timestamp = CURRENT_TIMESTAMP,
        updated_at = CURRENT_TIMESTAMP;
    `;
    await client.query(registryUpsertSql, [deviceId, resolvedProductType]);

    // 3. HARDWARE SESSION & PAIRING STATE MACHINE
    const eventType = event.event;
    const status = event.status;
    const pairedDevice = derivePairedDevice(deviceId, event);
    const isRxDevice = baseDeviceId.startsWith('RX') || baseDeviceId.startsWith('LD');
    const rxId = isRxDevice ? deviceId : pairedDevice;
    const txId = !isRxDevice ? deviceId : pairedDevice;

    if (topic.includes('/status') || ['PAIR_START', 'PAIR_END', 'UNEXPECTED_DISCONNECT'].includes(eventType)) {
      if (eventType === 'PAIR_START' || status === 'PAIRED') {
        const existing = await client.query(
          "SELECT id FROM shunting_sessions WHERE (rx_device_id = $1 OR ld_code = $1) AND (status = 'LIVE' OR session_status = 'LIVE')",
          [rxId]
        );

        if (existing.rows.length === 0) {
          if (!isPairingActive(event, distanceCm)) {
            console.log(`[Lambda] Ignored ghost session: ${rxId} - no real pairing evidence.`);
          } else {
            await createLiveSession(client, { rxId, txId });
          }
        }
      } else if (eventType === 'PAIR_END' || status === 'IDLE') {
        const finalVal = event.final_distance_cm ?? distanceCm ?? 0;
        await client.query(`
          UPDATE shunting_sessions
          SET 
            session_end = NOW(),
            end_time = NOW(),
            session_status = 'COMPLETED',
            status = 'COMPLETED',
            final_distance_cm = $1::numeric,
            final_placement_distance = $1::numeric / 100.0,
            updated_at = NOW()
          WHERE (rx_device_id = $2 OR ld_code = $2 OR tx_device_id = $3 OR de_code = $3) AND (status = 'LIVE' OR session_status = 'LIVE')
        `, [finalVal, rxId, txId]);
        console.log(`[Lambda] Session Ended: ${rxId} / ${txId}`);
      } else if (eventType === 'UNEXPECTED_DISCONNECT' || status === 'OFFLINE') {
        await client.query(`
          UPDATE shunting_sessions
          SET 
            session_end = NOW(),
            end_time = NOW(),
            session_status = 'TIMED_OUT',
            status = 'TIMED_OUT',
            manual_close_reason = 'Hardware Unexpected Disconnect / LWT',
            updated_at = NOW()
          WHERE (rx_device_id = $1 OR ld_code = $1 OR tx_device_id = $2 OR de_code = $2) AND (status = 'LIVE' OR session_status = 'LIVE')
        `, [rxId, txId]);
        console.log(`[Lambda] Session Timed Out: ${rxId} / ${txId}`);
      }
    }

    // 4. Distance Telemetry Point from TX or RX
    if (distanceCm !== null && distanceCm !== undefined) {
      const point = JSON.stringify({
        t: event.cloud_timestamp || Date.now(),
        d_cm: distanceCm,
        speed_kmh: speedKmh || 0.0,
        battery: battery,
        signal: signal
      });

      const readings = event.readings || {};
      const selectedTargetId = readings.selected_target_id ?? event.selected_target_id;

      if (selectedTargetId === 0) {
        await client.query(`
          UPDATE shunting_sessions
          SET 
            session_end = NOW(),
            end_time = NOW(),
            session_status = 'COMPLETED',
            status = 'COMPLETED',
            manual_close_reason = 'Hardware un-paired (target=0)',
            updated_at = NOW()
          WHERE (rx_device_id = $1 OR ld_code = $1) AND (status = 'LIVE' OR session_status = 'LIVE')
        `, [rxId]);
        await client.end();
        return { statusCode: 200, body: JSON.stringify({ success: true, message: 'Unpaired' }) };
      }

      const updateRes = await client.query(`
        UPDATE shunting_sessions
        SET 
          distance_trajectory = COALESCE(distance_trajectory, '[]'::jsonb) || $1::jsonb,
          final_distance_cm = $2::numeric,
          final_placement_distance = $2::numeric / 100.0,
          minimum_distance = LEAST(COALESCE(minimum_distance, $2::numeric / 100.0), $2::numeric / 100.0),
          updated_at = NOW()
        WHERE (tx_device_id = $3 OR de_code = $3 OR rx_device_id = $4 OR ld_code = $4)
          AND (status = 'LIVE' OR session_status = 'LIVE')
      `, [point, distanceCm, txId, rxId]);

      if (updateRes.rowCount === 0) {
        if (isPairingActive(event, distanceCm)) {
          await createLiveSession(client, {
            rxId,
            txId,
            distanceCm,
            initialPoint: JSON.parse(point)
          });
        }
      }
    }

    // 5. Insert into legacy telemetry_data for compatibility
    try {
      await client.query(
        'INSERT INTO telemetry_data (device_id, payload, recorded_at) VALUES ($1, $2, CURRENT_TIMESTAMP)',
        [deviceId, JSON.stringify(event)]
      );
    } catch (_) {}

    await client.end();
    return { statusCode: 200, body: JSON.stringify({ success: true, id: res.rows[0].id }) };
  } catch (err) {
    console.error('Database Error in Lambda:', err);
    try { await client.end(); } catch (_) {}
    return { statusCode: 500, body: err.message };
  }
};
