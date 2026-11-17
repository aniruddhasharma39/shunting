const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '../.env') });
const pool = require('../config/db');

async function checkAlerts() {
  const res = await pool.query("SELECT column_name, data_type FROM information_schema.columns WHERE table_name = 'alerts'");
  console.log('ALERTS columns:', res.rows.map(r => r.column_name));
  await pool.query(`
    ALTER TABLE alerts
    ADD COLUMN IF NOT EXISTS lc_gate_number VARCHAR(50) DEFAULT NULL;
  `);
  console.log('LC Gate column added to alerts if not exists');
  process.exit(0);
}

checkAlerts().catch(e => { console.error(e); process.exit(1); });

