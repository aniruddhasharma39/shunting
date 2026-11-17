const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '../.env') });
const db = require('../config/db');

async function clean() {
  await db.query(`DELETE FROM device_registry WHERE device_id IN ('Test RX', 'TX-09', 'TX test')`);
  await db.query(`DELETE FROM devices WHERE device_code IN ('Test RX', 'TX-09', 'TX test')`);
  console.log('Cleaned dummy devices successfully.');
  process.exit(0);
}

clean();

