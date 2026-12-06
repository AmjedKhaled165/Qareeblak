const { Pool } = require('pg');
if (!process.env.DATABASE_URL) {
  throw new Error('DATABASE_URL environment variable is required');
}
const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: true } : undefined
});
async function query() {
  const res = await pool.query("SELECT id, source, courier_id, supervisor_id FROM delivery_orders ORDER BY id DESC LIMIT 5;");
  console.log(res.rows);
  pool.end();
}
query().catch(console.error);
