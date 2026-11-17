const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '../.env') });
const pool = require('../config/db');

async function migrate() {
  try {
    console.log('Connecting to database...');
    await pool.query(`
      ALTER TABLE yard_lines 
      ADD COLUMN IF NOT EXISTS has_lc_gate BOOLEAN DEFAULT FALSE,
      ADD COLUMN IF NOT EXISTS lc_gate_number VARCHAR(50) DEFAULT NULL,
      ADD COLUMN IF NOT EXISTS lc_gate_status VARCHAR(50) DEFAULT 'CLOSED_INTERLOCKED',
      ADD COLUMN IF NOT EXISTS lc_gate_distance DOUBLE PRECISION DEFAULT NULL;
    `);
    console.log('Successfully added LC Gate columns to yard_lines table!');
    process.exit(0);
  } catch (error) {
    console.error('Migration failed:', error);
    process.exit(1);
  }
}

migrate();

