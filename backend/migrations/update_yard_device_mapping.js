const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '../.env') });
const db = require('../config/db');
const bcrypt = require('bcrypt');

async function migrate() {
  try {
    console.log('--- Step 1: Standardizing Yard Zone & Division mappings ---');

    // 1. Khatipura Yard (NWR - Jaipur Division)
    const kwpRes = await db.query(`
      UPDATE yards 
      SET yard_name = 'Khatipura Station Yard',
          yard_code = 'KWP',
          zone = 'North Western Railway (NWR)',
          division = 'Jaipur Division',
          status = 'Active'
      WHERE id = '428b0151-9cb5-4c60-9bdd-5097afeccc86'
      RETURNING id;
    `);
    const kwpYardId = kwpRes.rows[0].id;

    // 2. Ghorpadi Yard (CR - Pune Division)
    const gprRes = await db.query(`
      UPDATE yards 
      SET yard_name = 'Ghorpadi Yard',
          yard_code = 'GPR',
          zone = 'Central Railway (CR)',
          division = 'Pune Division',
          status = 'Active'
      WHERE id = 'ebc24893-a459-454c-973d-3d795232d376'
      RETURNING id;
    `);
    const gprYardId = gprRes.rows[0].id;

    console.log('--- Step 2: Updating devices to full AWS Thing names (NWR-JPR-KWP-...) ---');
    const oldCodes = [
      'TX-02', 'TX-08', 'TX-09', 'TX-10', 'TX-11', 'TX-12', 'TX-13', 'TX-14',
      'TX-15', 'TX-16', 'TX-17', 'TX-18', 'TX-19', 'TX-25',
      'RX-01', 'RX-02', 'RX-03', 'RX-04', 'RX-05', 'RX-07'
    ];

    for (const code of oldCodes) {
      const fullCode = `NWR-JPR-KWP-${code}`;
      
      const existingReg = await db.query('SELECT id FROM device_registry WHERE device_id = $1', [fullCode]);
      if (existingReg.rows.length > 0) {
        await db.query('DELETE FROM device_registry WHERE device_id = $1', [code]);
      } else {
        await db.query(`
          UPDATE device_registry 
          SET device_id = $1, yard_id = $2
          WHERE device_id = $3
        `, [fullCode, kwpYardId, code]);
      }

      const existingDev = await db.query('SELECT id FROM devices WHERE device_code = $1', [fullCode]);
      if (existingDev.rows.length > 0) {
        await db.query('DELETE FROM devices WHERE device_code = $1', [code]);
      } else {
        await db.query(`
          UPDATE devices 
          SET device_code = $1, yard_id = $2
          WHERE device_code = $3
        `, [fullCode, kwpYardId, code]);
      }

      // Update device_telemetry
      await db.query(`
        UPDATE device_telemetry 
        SET device_id = $1
        WHERE device_id = $2
      `, [fullCode, code]);
    }

    console.log('--- Step 3: Adding Central Railway Pune Division (CR-PA-GPR-...) devices ---');
    const puneDevices = [
      { id: 'CR-PA-GPR-TX-01', name: 'Ghorpadi Dead End Device 01', type: 'TRANSMITTER', devType: 'Dead End Device', serial: 'SN-CR-GPR-TX-01' },
      { id: 'CR-PA-GPR-TX-02', name: 'Ghorpadi Dead End Device 02', type: 'TRANSMITTER', devType: 'Dead End Device', serial: 'SN-CR-GPR-TX-02' },
      { id: 'CR-PA-GPR-RX-01', name: 'Ghorpadi Loco Device 01', type: 'RECEIVER', devType: 'Loco Device', serial: 'SN-CR-GPR-RX-01' },
      { id: 'CR-PA-GPR-RX-02', name: 'Ghorpadi Loco Device 02', type: 'RECEIVER', devType: 'Loco Device', serial: 'SN-CR-GPR-RX-02' },
    ];

    for (const d of puneDevices) {
      // Upsert device_registry
      await db.query(`
        INSERT INTO device_registry (
          device_id, device_name, serial_number, product_type, device_type,
          hardware_version, firmware_version, yard_id, health_status, sensors_config
        ) VALUES ($1, $2, $3, $4, $5, '1.0', '2.0.0', $6, 'ONLINE', '[]'::jsonb)
        ON CONFLICT (device_id) DO UPDATE 
        SET device_name = $2, yard_id = $6, health_status = 'ONLINE';
      `, [d.id, d.name, d.serial, d.type, d.devType, gprYardId]);

      // Upsert devices
      await db.query(`
        INSERT INTO devices (
          device_code, device_name, serial_number, device_type,
          firmware_version, yard_id, device_status, online_status
        ) VALUES ($1, $2, $3, $4, '2.0.0', $5, 'Active', 'ONLINE')
        ON CONFLICT (device_code) DO UPDATE 
        SET device_name = $2, yard_id = $5, online_status = 'ONLINE';
      `, [d.id, d.name, d.serial, d.devType, gprYardId]);
    }

    // Configure a line for Ghorpadi Yard
    await db.query(`
      UPDATE yard_lines 
      SET line_name = 'Ghorpadi Pit Line 1', line_type = 'Pit Line', line_number = 'GPR-PL-01', status = 'Active'
      WHERE yard_id = $1;
    `, [gprYardId]);

    console.log('--- Step 4: Ensuring Pune Division Users Exist ---');
    const salt = await bcrypt.genSalt(10);
    const hash = await bcrypt.hash('password123', salt);

    // Pune Division Admin
    const puneAdminRes = await db.query(`
      INSERT INTO users (full_name, employee_id, email, designation, password_hash, role, is_active)
      VALUES ('Pune Division Officer', 'CR-PA-0001', 'pune.admin@safeshunt.com', 'Division Administrator', $1, 'division_admin', TRUE)
      ON CONFLICT (employee_id) DO UPDATE SET is_active = TRUE
      RETURNING id;
    `, [hash]);
    const puneAdminId = puneAdminRes.rows[0].id;

    await db.query(`
      INSERT INTO user_division_assignments (user_id, division_name)
      VALUES ($1, 'Pune Division')
      ON CONFLICT DO NOTHING;
    `, [puneAdminId]);

    await db.query(`
      INSERT INTO user_zone_assignments (user_id, zone_name)
      VALUES ($1, 'Central Railway (CR)')
      ON CONFLICT DO NOTHING;
    `, [puneAdminId]);

    // Ghorpadi Yard Admin
    const gprAdminRes = await db.query(`
      INSERT INTO users (full_name, employee_id, email, designation, password_hash, role, is_active)
      VALUES ('Ghorpadi Yard Administrator', 'CR-PA-GPR-001', 'ghorpadi.admin@safeshunt.com', 'Yard Administrator', $1, 'yard_admin', TRUE)
      ON CONFLICT (employee_id) DO UPDATE SET is_active = TRUE
      RETURNING id;
    `, [hash]);
    const gprAdminId = gprAdminRes.rows[0].id;

    await db.query(`
      INSERT INTO user_yard_assignments (user_id, yard_id)
      VALUES ($1, $2)
      ON CONFLICT DO NOTHING;
    `, [gprAdminId, gprYardId]);

    console.log('✅ Migration completed successfully!');
    process.exit(0);
  } catch (err) {
    console.error('Migration failed:', err);
    process.exit(1);
  }
}

migrate();
