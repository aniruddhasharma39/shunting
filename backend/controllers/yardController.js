const db = require('../config/db');

// @desc    Create a new yard
// @route   POST /api/yards
// @access  Super Admin
const createYard = async (req, res) => {
  try {
    const { yard_name, zone, division, location } = req.body;
    if (!yard_name || !yard_name.trim()) {
      return res.status(400).json({ message: 'Yard name is required' });
    }
    if (!zone || !zone.trim()) {
      return res.status(400).json({ message: 'Zone is required. Please select a Zone.' });
    }
    if (!division || !division.trim()) {
      return res.status(400).json({ message: 'Division is required. Please select a Division.' });
    }

    const yard_code = 'YRD-' + Math.floor(1000 + Math.random() * 9000);
    const loc = location || `${division.trim()}, ${zone.trim()}`;

    const newYard = await db.query(
      'INSERT INTO yards (yard_code, yard_name, station, division, zone, yard_type, status) VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *',
      [yard_code, yard_name.trim(), loc, division.trim(), zone.trim(), 'Mixed', 'Active']
    );

    res.status(201).json(newYard.rows[0]);
  } catch (error) {
    console.error('Error in createYard:', error);
    res.status(500).json({ message: 'Server error creating yard' });
  }
};

// @desc    Get all yards
// @route   GET /api/yards
// @access  Super Admin / Yard Admin (filtered)
const getYards = async (req, res) => {
  try {
    let yards;
    let lines;

    let yardConditions = [];
    let yardParams = [];
    const user = req.user;

    // Role-based geographic access control (RBAC):
    // Super admins see all yards; zone/division/yard admins only see their assigned scope.
    if (user && user.role !== 'super_admin') {
      if (user.role === 'zone_admin' && user.assignedZones && user.assignedZones.length > 0) {
        yardParams.push(user.assignedZones);
        yardConditions.push(`y.zone = ANY($${yardParams.length})`);
      } else if (user.role === 'division_admin' && user.assignedDivisions && user.assignedDivisions.length > 0) {
        yardParams.push(user.assignedDivisions);
        yardConditions.push(`y.division = ANY($${yardParams.length})`);
      } else if (['yard_admin', 'supervisor', 'shunter'].includes(user.role)) {
        if (user.assignedYardIds && user.assignedYardIds.length > 0) {
          yardParams.push(user.assignedYardIds);
          yardConditions.push(`y.id = ANY($${yardParams.length})`);
        } else {
          yardConditions.push('1=0');
        }
      }
    }

    let yardWhere = yardConditions.length > 0 ? 'WHERE ' + yardConditions.join(' AND ') : '';
    
    yards = await db.query(`SELECT y.* FROM yards y ${yardWhere} ORDER BY y.created_at DESC`, yardParams);
    
    // For lines, filter by the same yards
    let lineWhere = yardConditions.length > 0 ? 'WHERE yl.yard_id IN (SELECT id FROM yards y ' + yardWhere + ')' : '';
    
    lines = await db.query(`
      SELECT yl.*, COALESCE(d.device_code, dr.device_id) as assigned_de, COALESCE(d.id, dr.id) as assigned_device_id 
      FROM yard_lines yl 
      LEFT JOIN devices d ON d.assigned_line_id = yl.id AND (d.device_type = 'Dead-End' OR d.device_code ILIKE 'TX%' OR d.device_code ILIKE 'DE%')
      LEFT JOIN device_registry dr ON dr.assigned_line_id = yl.id AND (dr.product_type ILIKE '%TRANSMITTER%' OR dr.device_id ILIKE 'TX%' OR dr.device_id ILIKE 'DE%')
      ${lineWhere}
      ORDER BY yl.created_at DESC
    `, yardParams);
    
    // Group lines by yard
    const mappedYards = yards.rows.map(y => {
        return {
            ...y,
            lines: lines.rows.filter(l => l.yard_id === y.id)
        };
    });

    res.json(mappedYards);
  } catch (error) {
    console.error('Error in getYards:', error);
    res.status(500).json({ message: 'Server error fetching yards' });
  }
};

// @desc    Create a new line for a yard
// @route   POST /api/yards/:yardId/lines
// @access  Super Admin
const addYardLine = async (req, res) => {
  try {
    const { yardId } = req.params;
    const { line_code, line_name, line_type, has_lc_gate, lc_gate_number, lc_gate_status, lc_gate_distance } = req.body;

    if (!line_name || !line_name.trim()) {
      return res.status(400).json({ message: 'Line name is required' });
    }
    const selectedLineType = line_type || 'Pit Line';
    const effectiveCode = line_code || `${selectedLineType.split(' ')[0].toUpperCase()}-${Math.floor(10 + Math.random() * 90)}`;
    const deadEndName = `${line_name.trim()} Dead End`;

    const hasLc = Boolean(has_lc_gate);
    const lcNum = hasLc ? (lc_gate_number ? String(lc_gate_number).trim() : 'LC Gate') : null;
    const lcStatus = hasLc ? (lc_gate_status || 'CLOSED_INTERLOCKED') : null;
    const lcDist = hasLc && lc_gate_distance ? parseFloat(lc_gate_distance) : null;

    const newLine = await db.query(
      `INSERT INTO yard_lines (
        yard_id, line_number, line_name, dead_end_name, line_type, status,
        has_lc_gate, lc_gate_number, lc_gate_status, lc_gate_distance
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING *`,
      [
        yardId,
        effectiveCode,
        line_name.trim(),
        deadEndName,
        selectedLineType,
        'Active',
        hasLc,
        lcNum,
        lcStatus,
        lcDist
      ]
    );

    res.status(201).json(newLine.rows[0]);
  } catch (error) {
    console.error('Error in addYardLine:', error);
    res.status(500).json({ message: 'Server error creating yard line' });
  }
};

// @desc    Get lines for a specific yard
// @route   GET /api/yards/:yardId/lines
// @access  Private
const getYardLines = async (req, res) => {
  try {
    const { yardId } = req.params;
    const lines = await db.query('SELECT * FROM yard_lines WHERE yard_id = $1 ORDER BY created_at DESC', [yardId]);
    res.json(lines.rows);
  } catch (error) {
    console.error('Error in getYardLines:', error);
    res.status(500).json({ message: 'Server error fetching yard lines' });
  }
};

// @desc    Assign a yard to a user
// @route   POST /api/yards/assign
// @access  Super Admin
const assignYardToUser = async (req, res) => {
  try {
    const { userId, yardId } = req.body;
    if (!userId || !yardId) {
      return res.status(400).json({ message: 'User ID and Yard ID are required' });
    }
    await db.query(
      'INSERT INTO user_yard_assignments (user_id, yard_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [userId, yardId]
    );
    res.status(201).json({ message: 'Yard assigned successfully' });
  } catch (error) {
    console.error('Error assigning yard:', error);
    res.status(500).json({ message: 'Server error assigning yard' });
  }
};

// @desc    Remove yard assignment from a user
// @route   DELETE /api/yards/assign
// @access  Super Admin
const removeYardAssignment = async (req, res) => {
  try {
    const { userId, yardId } = req.body;
    if (!userId || !yardId) {
      return res.status(400).json({ message: 'User ID and Yard ID are required' });
    }
    await db.query(
      'DELETE FROM user_yard_assignments WHERE user_id = $1 AND yard_id = $2',
      [userId, yardId]
    );
    res.status(200).json({ message: 'Yard assignment removed successfully' });
  } catch (error) {
    console.error('Error removing yard assignment:', error);
    res.status(500).json({ message: 'Server error removing assignment' });
  }
};

// @desc    Delete a yard (cascades to lines)
// @route   DELETE /api/yards/:yardId
// @access  Super Admin
const deleteYard = async (req, res) => {
  try {
    const { yardId } = req.params;

    // Check if any devices are assigned to this yard or any of its lines in devices or device_registry
    const devRegRes = await db.query(
      'SELECT COUNT(*) FROM device_registry WHERE yard_id = $1 OR assigned_line_id IN (SELECT id FROM yard_lines WHERE yard_id = $1)',
      [yardId]
    );
    const devRes = await db.query(
      'SELECT COUNT(*) FROM devices WHERE yard_id = $1 OR assigned_line_id IN (SELECT id FROM yard_lines WHERE yard_id = $1)',
      [yardId]
    );

    if (parseInt(devRegRes.rows[0].count) > 0 || parseInt(devRes.rows[0].count) > 0) {
      return res.status(400).json({
        message: 'Cannot delete yard: Devices are currently assigned to this yard or its lines. Please unassign all devices first in the Admin Console to prevent orphaned hardware.'
      });
    }

    // Check active live sessions
    const sessionRes = await db.query(
      "SELECT COUNT(*) FROM shunting_sessions WHERE yard_id = $1 AND (status = 'LIVE' OR session_status = 'LIVE')",
      [yardId]
    );
    if (parseInt(sessionRes.rows[0].count) > 0) {
      return res.status(400).json({
        message: 'Cannot delete yard: Live shunting operations are currently in progress in this yard.'
      });
    }

    // Begin transaction to ensure atomic deletion
    await db.query('BEGIN');
    
    // Delete assignments first
    await db.query('DELETE FROM user_yard_assignments WHERE yard_id = $1', [yardId]);
    
    // Delete lines next
    await db.query('DELETE FROM yard_lines WHERE yard_id = $1', [yardId]);
    
    // Delete the yard
    const yardResult = await db.query('DELETE FROM yards WHERE id = $1 RETURNING id', [yardId]);
    
    if (yardResult.rows.length === 0) {
      await db.query('ROLLBACK');
      return res.status(404).json({ message: 'Yard not found' });
    }

    await db.query('COMMIT');
    res.status(200).json({ message: 'Yard deleted successfully' });
  } catch (error) {
    await db.query('ROLLBACK');
    console.error('Error deleting yard:', error);
    res.status(500).json({ message: 'Server error deleting yard' });
  }
};

// @desc    Delete a yard line
// @route   DELETE /api/yards/:yardId/lines/:lineId
// @access  Super Admin
const deleteYardLine = async (req, res) => {
  try {
    const { lineId } = req.params;

    // Check if any devices are assigned to this line in devices or device_registry
    const devRegRes = await db.query('SELECT COUNT(*) FROM device_registry WHERE assigned_line_id = $1', [lineId]);
    const devRes = await db.query('SELECT COUNT(*) FROM devices WHERE assigned_line_id = $1', [lineId]);
    if (parseInt(devRegRes.rows[0].count) > 0 || parseInt(devRes.rows[0].count) > 0) {
      return res.status(400).json({
        message: 'Cannot delete line: Devices are currently assigned to it. Please unassign all devices first to prevent orphaned hardware.'
      });
    }

    // Also check if any active shunting sessions are on this line
    const sessionRes = await db.query(
      "SELECT COUNT(*) FROM shunting_sessions WHERE line_id = $1 AND (status = 'LIVE' OR session_status = 'LIVE')",
      [lineId]
    );
    if (parseInt(sessionRes.rows[0].count) > 0) {
      return res.status(400).json({
        message: 'Cannot delete line: Active live shunting sessions are currently in progress on this line.'
      });
    }

    await db.query('DELETE FROM yard_lines WHERE id = $1', [lineId]);
    res.status(200).json({ message: 'Yard line deleted successfully' });
  } catch (error) {
    console.error('Error deleting yard line:', error);
    if (error.code === '23503') { // Foreign key constraint violation
      return res.status(400).json({ message: 'Cannot delete line because it is currently in use.' });
    }
    res.status(500).json({ message: 'Server error deleting yard line' });
  }
};

// @desc    Public Zone -> Division -> Station -> Yard hierarchy for registration
// @route   GET /api/yards/public-hierarchy
// @access  Public
const getPublicHierarchy = async (req, res) => {
  try {
    const yardsRes = await db.query(`
      SELECT id, yard_name, yard_code, zone, division, station
      FROM yards
      WHERE status = 'Active'
      ORDER BY zone ASC NULLS LAST, division ASC NULLS LAST, station ASC NULLS LAST, yard_name ASC
    `);

    const zoneAdminsRes = await db.query(`SELECT DISTINCT zone_name FROM user_zone_assignments WHERE zone_name IS NOT NULL`);
    const divAdminsRes = await db.query(`SELECT DISTINCT division_name FROM user_division_assignments WHERE division_name IS NOT NULL`);

    const zoneMap = new Map();
    const ensureZone = (zName) => {
      const key = (zName || '').trim();
      if (!key) return null;
      if (!zoneMap.has(key)) zoneMap.set(key, { zone: key, divisions: new Map() });
      return zoneMap.get(key);
    };

    for (const r of zoneAdminsRes.rows) {
      ensureZone(r.zone_name);
    }

    for (const y of yardsRes.rows) {
      const zObj = ensureZone(y.zone || 'Unassigned Zone');
      const divName = (y.division || 'Unassigned Division').trim();
      if (!zObj.divisions.has(divName)) {
        zObj.divisions.set(divName, { division: divName, stations: new Map() });
      }
      const dObj = zObj.divisions.get(divName);
      const stName = (y.station || 'General').trim();
      if (!dObj.stations.has(stName)) {
        dObj.stations.set(stName, { station: stName, yards: [] });
      }
      dObj.stations.get(stName).yards.push({
        id: y.id,
        yard_name: y.yard_name,
        yard_code: y.yard_code,
      });
    }

    const zones = Array.from(zoneMap.values()).map((z) => ({
      zone: z.zone,
      divisions: Array.from(z.divisions.values()).map((d) => ({
        division: d.division,
        stations: Array.from(d.stations.values()),
      })),
    }));

    res.json({
      zones,
      extraDivisions: divAdminsRes.rows.map((r) => r.division_name).filter(Boolean),
    });
  } catch (error) {
    console.error('Error in getPublicHierarchy:', error);
    res.status(500).json({ message: 'Server error fetching location hierarchy' });
  }
};

module.exports = {
  createYard,
  getYards,
  getPublicHierarchy,
  addYardLine,
  getYardLines,
  assignYardToUser,
  removeYardAssignment,
  deleteYard,
  deleteYardLine
};
