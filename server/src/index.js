import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import pool from './db.js';

const app = express();
app.use(cors());
app.use(express.json());


app.get('/api/health', async (req, res) => {
  const result = await pool.query('SELECT now() AS db_time');
  res.json({ ok: true, dbTime: result.rows[0].db_time });
});

const port = process.env.PORT || 4000;
app.listen(port, () => console.log(`Server running on http://localhost:${port}`));