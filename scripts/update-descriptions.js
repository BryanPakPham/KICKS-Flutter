#!/usr/bin/env node
// =====================================================================
// Chỉ cập nhật TRƯỜNG MÔ TẢ (description) của sản phẩm trên Firestore
// theo scripts/data/products.json. KHÔNG đụng tới tên, giá, màu, size,
// danh mục hay tồn kho (khác với seed-firestore.js --update).
//
//   node update-descriptions.js --dry-run   # chỉ in ra, không ghi
//   node update-descriptions.js             # cập nhật thật
// =====================================================================
const { admin, parseArgs } = require('./_init');
const products = require('./data/products.json');

const DRY = !!parseArgs(process.argv)['dry-run'];
const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

async function main() {
  let updated = 0, same = 0, missing = 0;

  for (const p of products) {
    const ref = db.collection('products').doc(String(p.id));
    const snap = await ref.get();

    if (!snap.exists) {
      console.log(`? Chưa có trên Firestore: #${p.id} ${p.name}`);
      missing++;
      continue;
    }

    if (snap.data().description === p.description) {
      console.log(`= Đã đúng: #${p.id} ${p.name}`);
      same++;
      continue;
    }

    console.log(`~ #${p.id} ${p.name}\n    cũ: ${snap.data().description}\n    mới: ${p.description}`);
    if (!DRY) {
      await ref.update({
        description: p.description,
        updatedAt: FieldValue.serverTimestamp(),
        updatedBy: 'update-descriptions-script',
      });
    }
    updated++;
  }

  console.log(
    `\n===== KẾT QUẢ ${DRY ? '(DRY RUN - chưa ghi gì) ' : ''}=====\n` +
      `Cập nhật: ${updated} | Đã đúng: ${same} | Chưa có: ${missing}`,
  );
}

main().then(() => process.exit(0)).catch((e) => { console.error(e); process.exit(1); });
