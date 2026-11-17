const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '../.env') });
const db = require('../config/db');

async function updateNezha() {
  await db.query(`
    UPDATE yards 
    SET yard_name = 'Mumbai Central Coaching Yard',
        yard_code = 'BCT',
        zone = 'Western Railway (WR)',
        division = 'Mumbai Central Division'
    WHERE id = '48bf8e4c-ea4d-4e24-9528-4205169a8956'
  `);
  console.log('Updated nezha yard to Mumbai Central Coaching Yard');
  process.exit(0);
}

updateNezha();

