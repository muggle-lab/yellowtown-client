import express from 'express';
import pg from 'pg';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { readFile } from 'node:fs/promises';

const { DATABASE_URL, FIREBASE_PROJECT_ID, FIREBASE_AUTH_EMULATOR_HOST } = process.env;
if (!DATABASE_URL || !FIREBASE_PROJECT_ID) throw Error('Set DATABASE_URL and FIREBASE_PROJECT_ID');
if (FIREBASE_AUTH_EMULATOR_HOST && !FIREBASE_PROJECT_ID.startsWith('demo-')) {
  throw Error('Use a demo project for the local emulator');
}
initializeApp({projectId: FIREBASE_PROJECT_ID});
const db = new pg.Pool({connectionString: DATABASE_URL});
const catalog = JSON.parse(await readFile(new URL('../assets/anyang_institutions.json', import.meta.url)));
const codes = new Set(catalog.map(row => row.kindercode));
const app = express();
app.disable('x-powered-by');
app.use(express.json({limit:'32kb'}));
app.use(async (req,res,next) => {
  res.set('Cache-Control','no-store');
  try {
    const token = req.get('Authorization')?.match(/^Bearer (\S+)$/)?.[1];
    if (!token) return res.sendStatus(401);
    req.uid = (await getAuth().verifyIdToken(token)).uid;
    next();
  } catch { res.sendStatus(401); }
});
app.param('code',(req,res,next,code) => codes.has(code) ? next() : res.sendStatus(404));
const route = '/schools/:code/reviews';
app.get(route, async (req,res) => {
  const {rows:[result]} = await db.query(`
    SELECT CASE WHEN EXISTS (SELECT 1 FROM reviews WHERE author_uid=$1)
      THEN COALESCE((SELECT json_agg(json_build_object(
        'id', id::text, 'body', body, 'date', created_at, 'mine', author_uid=$1
      ) ORDER BY created_at DESC,id DESC) FROM reviews WHERE kindergarten_code=$2),'[]'::json)
      END AS reviews`,[req.uid,req.params.code]);
  res.json(result);
});
function bodyText(req,res,next) {
  if (typeof req.body?.body !== 'string' || !req.body.body.trim() || req.body.body.length>4000) return res.sendStatus(400);
  next();
}
app.post(route,bodyText,async (req,res) => {
  await db.query('INSERT INTO reviews(kindergarten_code,author_uid,body) VALUES ($1,$2,$3)',[req.params.code,req.uid,req.body.body.trim()]);
  res.sendStatus(201);
});
const item = route+'/:id';
app.param('id',(req,res,next,id) => /^[1-9][0-9]{0,17}$/.test(id) ? next() : res.sendStatus(404));
app.patch(item,bodyText,async (req,res) => {
  const result = await db.query('UPDATE reviews SET body=$4,updated_at=now() WHERE id=$1 AND kindergarten_code=$2 AND author_uid=$3',[req.params.id,req.params.code,req.uid,req.body.body.trim()]);
  res.sendStatus(result.rowCount ? 204 : 404);
});
app.delete(item,async (req,res) => {
  const result = await db.query('DELETE FROM reviews WHERE id=$1 AND kindergarten_code=$2 AND author_uid=$3',[req.params.id,req.params.code,req.uid]);
  res.sendStatus(result.rowCount ? 204 : 404);
});
app.post(item+'/reports',bodyText,async (req,res) => {
  const result = await db.query(`INSERT INTO review_reports(review_id, reporter_uid,reason)
    SELECT id,$3,$4 FROM reviews WHERE id=$1 AND kindergarten_code=$2 AND author_uid<>$3
    AND EXISTS (SELECT 1 FROM reviews WHERE author_uid=$3)
    ON CONFLICT (review_id,reporter_uid) DO UPDATE SET reason=excluded.reason`,
    [req.params.id,req.params.code,req.uid,req.body.body.trim()]);
  res.sendStatus(result.rowCount ? 204 : 404);
});
app.use((err,req,res,next) => res.sendStatus(err.status || 500));
app.listen(Number(process.env.PORT || 8787),'127.0.0.1');
