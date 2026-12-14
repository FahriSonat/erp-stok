import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const schemaSql = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');
const migrationSql = fs.readFileSync(
  path.resolve(__dirname, '../migrations/20260929_product_controls.sql'),
  'utf8',
);

const db = new PGlite();

// Supabase auth şeması ve rolleri için PGlite test taklidi
await db.exec(`
  do $$
  begin
    if not exists (select 1 from pg_roles where rolname = 'anon') then
      create role anon nologin;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'authenticated') then
      create role authenticated nologin;
    end if;
  end$$;

  create schema if not exists auth;
  create or replace function auth.uid()
  returns uuid
  language sql
  stable
  as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
  $$;
`);

// Schema + migration iki kez çalıştırılır (idempotency doğrulaması)
await db.exec(schemaSql);
await db.exec(migrationSql);
await db.exec(migrationSql);

const wsA = '11111111-1111-4111-8111-111111111111';
const wsB = '22222222-2222-4222-8222-222222222222';
const adminA = 'aaaa1111-1111-4111-8111-111111111111';
const staffA = 'bbbb1111-1111-4111-8111-111111111111';
const adminB = 'cccc2222-2222-4222-8222-222222222222';
const prod1 = 'dddd1111-1111-4111-8111-111111111111';

await db.exec(`
  insert into public.workspaces (id, name) values
    ('${wsA}', 'A Çalışma Alanı'),
    ('${wsB}', 'B Çalışma Alanı');

  insert into public.profiles (id, workspace_id, name, role, active) values
    ('${adminA}', '${wsA}', 'Admin A', 'admin', true),
    ('${staffA}', '${wsA}', 'Çalışan A', 'staff', true),
    ('${adminB}', '${wsB}', 'Admin B', 'admin', true);
`);

async function asUser(uid, fn) {
  await db.exec(`select set_config('request.jwt.claim.sub', '${uid}', false);`);
  await db.exec(`set local role authenticated;`);
  try {
    return await fn();
  } finally {
    await db.exec(`reset role;`);
  }
}

async function callOp(uid, op) {
  await db.exec('begin');
  try {
    await db.exec(`select set_config('request.jwt.claim.sub', '${uid}', true);`);
    await db.exec('set local role authenticated;');
    const res = await db.query('select public.apply_operation($1::jsonb) as res', [
      JSON.stringify(op),
    ]);
    await db.exec('commit');
    return res.rows[0].res;
  } catch (err) {
    await db.exec('rollback');
    throw err;
  }
}

async function getSnapshot(uid) {
  await db.exec('begin');
  try {
    await db.exec(`select set_config('request.jwt.claim.sub', '${uid}', true);`);
    await db.exec('set local role authenticated;');
    const res = await db.query('select public.inventory_snapshot() as snap');
    await db.exec('commit');
    return res.rows[0].snap;
  } catch (err) {
    await db.exec('rollback');
    throw err;
  }
}

// 1. Doğrudan tablo yazma/okuma reddi
await assert.rejects(
  async () => {
    await db.exec('begin');
    try {
      await db.exec('set local role authenticated;');
      await db.exec(`select * from public.products;`);
      await db.exec('commit');
    } catch (e) {
      await db.exec('rollback');
      throw e;
    }
  },
  /permission denied/i,
);

// 2. Admin ürün oluşturur ve aynı UUID ile idempotent tekrar gönderir
const eidCreate = 'eeee0001-1111-4111-8111-111111111111';
const createOp = {
  eid: eidCreate,
  type: 'saveProduct',
  actorId: staffA, // Sahte actorId gönderilse bile sunucu auth.uid() kullanmalı
  product: {
    id: prod1,
    name: 'Kahve',
    sku: 'KHV-01',
    category: 'İçecek',
    unit: 'kg',
    cost: 100,
    threshold: 5,
  },
};
const r1 = await callOp(adminA, createOp);
assert.equal(r1.status, 'ok');
const r1Dup = await callOp(adminA, createOp);
assert.equal(r1Dup.status, 'duplicate');

// 3. Çalışan stok girişi yapamaz
await assert.rejects(
  () =>
    callOp(staffA, {
      eid: 'eeee0002-1111-4111-8111-111111111111',
      type: 'move',
      productId: prod1,
      amount: 10,
      outgoing: false,
    }),
  /yöneticidedir/i,
);

// 4. Admin 10 kg giriş yapar; sunucu maliyeti (100) ile valueDelta = 1000 hesaplanır
await callOp(adminA, {
  eid: 'eeee0003-1111-4111-8111-111111111111',
  type: 'move',
  productId: prod1,
  amount: 10,
  outgoing: false,
  note: 'Alım',
});

// 5. Çalışan 4 kg çıkış yapar -> stok 6 kalır; 7 kg çıkış atomik olarak reddedilir
await callOp(staffA, {
  eid: 'eeee0004-1111-4111-8111-111111111111',
  type: 'move',
  productId: prod1,
  amount: 4,
  outgoing: true,
});
await assert.rejects(
  () =>
    callOp(staffA, {
      eid: 'eeee0005-1111-4111-8111-111111111111',
      type: 'move',
      productId: prod1,
      amount: 7,
      outgoing: true,
    }),
  /yetersiz stok/i,
);

// 6. Stok != 0 iken birim değiştirilemez
await assert.rejects(
  () =>
    callOp(adminA, {
      eid: 'eeee0006-1111-4111-8111-111111111111',
      type: 'saveProduct',
      expectedRevision: r1.revision,
      product: {
        id: prod1,
        name: 'Kahve',
        sku: 'KHV-01',
        category: 'İçecek',
        unit: 'adet',
        cost: 100,
        threshold: 5,
      },
    }),
  /birim değiştirilemez/i,
);

// 7. Sürüm çakışması (expectedRevision uyuşmazlığı) reddedilir
await assert.rejects(
  () =>
    callOp(adminA, {
      eid: 'eeee0007-1111-4111-8111-111111111111',
      type: 'saveProduct',
      expectedRevision: 'yanlis-revizyon',
      product: {
        id: prod1,
        name: 'Kahve',
        sku: 'KHV-01',
        category: 'İçecek',
        unit: 'kg',
        cost: 120,
        threshold: 5,
      },
    }),
  /sürüm çakışması/i,
);

// 8. Admin ürünü dondurur ve mesaj ekler; eski istemci (isFrozen göndermeyen) dondurmayı bozmaz
const rFreeze = await callOp(adminA, {
  eid: 'eeee0008-1111-4111-8111-111111111111',
  type: 'saveProduct',
  expectedRevision: r1.revision,
  product: {
    id: prod1,
    name: 'Kahve',
    sku: 'KHV-01',
    category: 'İçecek',
    unit: 'kg',
    cost: 120,
    threshold: 5,
    adminMessage: 'Sayım kilidi',
    isFrozen: true,
  },
});
await callOp(adminA, {
  eid: 'eeee0009-1111-4111-8111-111111111111',
  type: 'saveProduct',
  expectedRevision: rFreeze.revision,
  product: {
    id: prod1,
    name: 'Kahve',
    sku: 'KHV-01',
    category: 'İçecek',
    unit: 'kg',
    cost: 120,
    threshold: 5,
  },
});

// 9. Dondurulmuş üründe admin dahil çıkış/giriş reddedilir
await assert.rejects(
  () =>
    callOp(adminA, {
      eid: 'eeee0010-1111-4111-8111-111111111111',
      type: 'move',
      productId: prod1,
      amount: 1,
      outgoing: true,
    }),
  /dondurulmuştur/i,
);

// 10. Çalışma alanı izolasyonu ve üyelik iptali
const snapA = await getSnapshot(adminA);
const snapB = await getSnapshot(adminB);
assert.equal(snapA.products.length, 1);
assert.equal(snapA.products[0].isFrozen, true);
assert.equal(snapA.products[0].adminMessage, 'Sayım kilidi');
assert.equal(snapB.products.length, 0);

await db.exec(`update public.profiles set active = false where id = '${staffA}';`);
await assert.rejects(() => getSnapshot(staffA), /üyeliği bulunamadı/i);

console.log('Tüm PGlite SQL/RLS/RPC testleri başarıyla geçti.');
await db.close();
