const pool = require('../db');

class HalanProductRepository {
    constructor() {
        this._tableReadyPromise = null;
    }

    async ensureTable() {
        if (String(process.env.SKIP_RUNTIME_DDL || '').toLowerCase() === 'true') {
            return;
        }
        if (!this._tableReadyPromise) {
            this._tableReadyPromise = pool.query(`
                CREATE TABLE IF NOT EXISTS halan_products (
                    id SERIAL PRIMARY KEY,
                    name TEXT NOT NULL UNIQUE,
                    created_at TIMESTAMP DEFAULT NOW()
                )
            `).catch((err) => {
                this._tableReadyPromise = null;
                throw err;
            });
        }
        return this._tableReadyPromise;
    }

    async getAll() {
        await this.ensureTable();
        const result = await pool.query('SELECT id, name, created_at FROM halan_products ORDER BY name ASC');
        return result.rows;
    }

    async create(name) {
        await this.ensureTable();
        const check = await pool.query('SELECT id FROM halan_products WHERE name = $1', [name]);
        if (check.rows.length > 0) return null;
        const result = await pool.query('INSERT INTO halan_products (name) VALUES ($1) RETURNING id, name, created_at', [name]);
        return result.rows[0];
    }

    async delete(id) {
        await this.ensureTable();
        await pool.query('DELETE FROM halan_products WHERE id = $1', [id]);
    }
}

module.exports = new HalanProductRepository();
