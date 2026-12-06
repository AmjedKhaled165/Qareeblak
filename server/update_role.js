const { Pool } = require('pg');
if (!process.env.DATABASE_URL) {
    throw new Error('DATABASE_URL environment variable is required');
}
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
pool.query("UPDATE users SET user_type = 'partner_owner' WHERE id = 61")
.then(res => { console.log('Updated Amjed to partner_owner', res.rowCount); process.exit(0); })
.catch(e => { console.error(e); process.exit(1); })
