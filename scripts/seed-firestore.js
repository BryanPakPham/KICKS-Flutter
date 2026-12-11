#!/usr/bin/env node
// =====================================================================
// SEED: chuyển 13 sản phẩm, danh mục và mã giảm giá hiện có lên Firestore.
// An toàn khi chạy nhiều lần: KHÔNG tạo trùng, KHÔNG ghi đè tồn kho đã chỉnh.
//
//   node seed-firestore.js                 # tạo cái còn thiếu, tồn kho mặc định 20/biến thể
//   node seed-firestore.js --stock 50      # tồn kho ban đầu 50 cho biến thể mới
//   node seed-firestore.js --update        # cập nhật lại thông tin sản phẩm đã có (giữ tồn kho)
//   node seed-firestore.js --dry-run       # chỉ in ra, không ghi
// =====================================================================
const { admin, parseArgs, variantId } = require('./_init');
const products = require('./data/products.json');
const categories = require('./data/categories.json');
const coupons = require('./data/coupons.json');

const args = parseArgs(process.argv);
const DRY = !!args['dry-run'];
const UPDATE = !!args.update;
const STOCK = args.stock ? parseInt(args.stock, 10) : 20;
if (!Number.isInteger(STOCK) || STOCK < 0) {
  console.error('--stock phải là số nguyên >= 0');
  process.exit(1);
}

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

async function main() {
  let created = 0, skipped = 0, updated = 0, variantsCreated = 0;

  for (const p of products) {
    const ref = db.collection('products').doc(String(p.id));
    const snap = await ref.get();

    const doc = {
      id: p.id,
      productCode: p.productCode,
      name: p.name,
      slug: p.slug,
      brand: p.brand,
      price: p.price,
      description: p.description,
      categories: p.categories,
      colors: p.colors,
      isActive: p.isActive !== false,
      updatedAt: FieldValue.serverTimestamp(),
      updatedBy: 'seed-script',
    };

    if (!snap.exists) {
      console.log(`+ Tạo sản phẩm #${p.id} ${p.name}`);
      if (!DRY) await ref.set({ ...doc, createdAt: FieldValue.serverTimestamp() });
      created++;
    } else if (UPDATE) {
      console.log(`~ Cập nhật sản phẩm #${p.id} ${p.name}`);
      if (!DRY) await ref.set(doc, { merge: true });
      updated++;
    } else {
      console.log(`= Bỏ qua (đã có) #${p.id} ${p.name}`);
      skipped++;
    }

    // Biến thể (màu x size): chỉ tạo nếu chưa có -> không ghi đè tồn kho
    for (const c of p.colors) {
      for (const size of c.sizes) {
        const vref = ref.collection('variants').doc(variantId(c.name, size));
        const vsnap = DRY ? { exists: false } : await vref.get();
        if (!vsnap.exists) {
          if (!DRY) {
            await vref.set({
              color: c.name,
              size,
              stock: STOCK,
              sku: `${p.productCode}-${c.name}-${size}`.replace(/\s+/g, '').toUpperCase(),
              updatedAt: FieldValue.serverTimestamp(),
              updatedBy: 'seed-script',
            });
          }
          variantsCreated++;
        }
      }
    }
  }

  // Bộ đếm id sản phẩm cho sản phẩm tạo mới từ Admin Web
  const maxId = Math.max(...products.map((p) => p.id));
  const counterRef = db.collection('meta').doc('counters');
  const counterSnap = await counterRef.get();
  const current = counterSnap.exists ? Number(counterSnap.data().products || 0) : 0;
  if (current < maxId) {
    console.log(`Đặt bộ đếm sản phẩm = ${maxId}`);
    if (!DRY) await counterRef.set({ products: maxId }, { merge: true });
  }

  // Danh mục
  let catCreated = 0;
  for (let i = 0; i < categories.length; i++) {
    const name = categories[i];
    const id = name
      .normalize('NFD').replace(/[\u0300-\u036f]/g, '')
      .toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
    const ref = db.collection('categories').doc(id);
    if (!(await ref.get()).exists) {
      if (!DRY) await ref.set({ name, sortOrder: i, updatedAt: FieldValue.serverTimestamp() });
      catCreated++;
    }
  }

  // Mã giảm giá
  let couponCreated = 0;
  for (const c of coupons) {
    const ref = db.collection('coupons').doc(c.code);
    if (!(await ref.get()).exists) {
      if (!DRY) {
        await ref.set({
          ...c,
          startAt: null,
          expiresAt: null,
          usedCount: 0,
          createdAt: FieldValue.serverTimestamp(),
          updatedBy: 'seed-script',
        });
      }
      couponCreated++;
    }
  }

  console.log('\n===== KẾT QUẢ =====' + (DRY ? ' (DRY RUN - chưa ghi gì)' : ''));
  console.log(`Sản phẩm: tạo ${created}, cập nhật ${updated}, bỏ qua ${skipped} / tổng ${products.length}`);
  console.log(`Biến thể mới: ${variantsCreated} (tồn kho ban đầu ${STOCK})`);
  console.log(`Danh mục mới: ${catCreated} | Mã giảm giá mới: ${couponCreated}`);
}

main().then(() => process.exit(0)).catch((e) => { console.error(e); process.exit(1); });
