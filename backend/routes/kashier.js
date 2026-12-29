const express = require('express');
const router = express.Router();
const {
  getMerchantIncomingOrders,
  updateIncomingOrderStatus,
} = require('../supabase_repo/orders');
const { getMerchantProducts } = require('../supabase_repo/merchants');
const {
  getChatInbox,
  getChatMessages,
  saveChatMessage,
} = require('../supabase_repo/chat');
const { requireOptionalAuthorizedPhone } = require('./_middleware');
const { loginKashierStaff, loginKashierHub } = require('../supabase_repo/kashier_staff');
const market = require('../supabase_repo/kashier_market');
const purchases = require('../supabase_repo/kashier_purchases');
const accounting = require('../supabase_repo/kashier_accounting');
const partners = require('../supabase_repo/kashier_partners');
const { listDeskOrders, deskUpdateOrderStatus } = require('../supabase_repo/admin_ops');
const { saveCustomerOrder } = require('../supabase_repo/orders');
const {
  orderTouchesDepartment,
  allPosTicketsReady,
  departmentFromSubCategory,
} = require('../lib/pos_departments');

function readOrderMeta(row) {
  const payload =
    row?.order_payload && typeof row.order_payload === 'object' ? row.order_payload : {};
  // بعد تعديل الطلب تتغير lineItems فقط — هي الأحدث إن وُجدت.
  const items =
    Array.isArray(payload.lineItems) && payload.lineItems.length
      ? payload.lineItems
      : Array.isArray(payload.items)
        ? payload.items
        : [];
  const handledBy =
    payload.handledBy && typeof payload.handledBy === 'object' ? payload.handledBy : null;
  return {
    payload,
    handledBy,
    id: String(row?.id || payload.id || ''),
    orderNumber: String(payload.orderNumber || ''),
    customerPhone: String(row?.phone || payload.customerPhone || ''),
    customerName: String(payload.customerNameAr || payload.customerNameEn || ''),
    addressAr: String(
      payload.addressAr || payload.address || payload.deliveryAddress || payload.customerAddress || '',
    ),
    itemsNameAr: String(payload.itemsNameAr || ''),
    promoDiscountIqd: Number(payload.promoDiscountIqd || 0),
    paymentMethodAr: String(payload.paymentMethodAr || ''),
    statusKey: String(row?.status_key || payload.statusKey || 'pending'),
    deliveryStatusKey: String(row?.delivery_status_key || payload.deliveryStatusKey || ''),
    total: Number(payload.price || payload.total || 0),
    createdAt: String(row?.created_at || payload.createdAt || new Date().toISOString()),
    notes: String(payload.noteAr || payload.noteEn || ''),
    items: items.map((item) => ({
      productId: String(item.id || item.productId || ''),
      name: String(item.nameAr || item.name || item.nameEn || 'صنف'),
      quantity: Number(item.quantity || 1),
      unitPrice: Number(item.price || item.unitPrice || 0),
      isAvailable: item.isAvailable !== false,
      posDepartment:
        String(item.posDepartment || item.pos_department || '').trim() ||
        departmentFromSubCategory(item.subCategory || item.sub_category),
    })),
    posTickets: payload.posTickets || {},
    posEnabled: payload.posEnabled === true,
    deliveryFeeIqd: Number(payload.deliveryFeeIqd || 0),
    itemsSubtotalIqd: Number(payload.itemsSubtotalIqd || payload.price || 0),
  };
}

function mapProductRow(row) {
  return {
    id: String(row.id || ''),
    nameAr: String(row.name_ar || row.nameAr || ''),
    barcode: String(row.barcode || ''),
    price: Number(row.price || 0),
    cost: Number(row.cost || row.cost_price || 0),
    stockQuantity: Number(row.stock_quantity ?? row.stockQuantity ?? 0),
    category: String(row.category || ''),
    subCategory: String(row.sub_category || row.subCategory || ''),
    image: String(row.image_url || row.imageUrl || row.image || '').trim(),
    isAvailable: row.is_available !== false && row.isAvailable !== false,
  };
}

function mapInboxThread(row, merchantPhone) {
  const customerPhone = String(
    row.other_party_phone || row.customerPhone || row.thread_id || '',
  ).trim();
  return {
    threadId: String(row.thread_id || customerPhone),
    customerPhone: customerPhone || String(row.thread_id || ''),
    customerName: String(row.thread_title || row.other_party_name || ''),
    lastMessage: String(row.last_message || row.content || ''),
    unreadCount: Number(row.unread_count || 0),
    updatedAt: String(row.updated_at || row.created_at || new Date().toISOString()),
    merchantPhone,
  };
}

function requireHub(req, res) {
  if (req.kashierStaff?.department !== 'hub') {
    res.status(403).json({ message: 'هذه الشاشة لموظف كاشير الغيث فقط.' });
    return false;
  }
  return true;
}

function deskPhase(order) {
  const status = String(order.statusKey || '').trim();
  const delivery = String(order.deliveryStatusKey || '').trim();
  const courier = String(order.courierPhone || order.assignedCourierName || '').trim();
  if (status === 'rejected' || status === 'cancelled') return 'rejected';
  if (status === 'completed' || status === 'cash_received') return 'settled';
  if (status === 'courier_picked') return 'picked';
  if (
    status === 'ready_handoff' ||
    (String(order.adminNote || '').includes('تسليم مباشر') &&
      status !== 'completed')
  ) {
    return 'direct';
  }
  if (['picked_up', 'on_way', 'delivered', 'accepted'].includes(delivery) && status === 'delivering') {
    return delivery === 'waiting' ? 'ready' : 'picked';
  }
  if (status === 'delivering' && (courier && delivery !== 'waiting')) return 'picked';
  if (status === 'delivering') return 'ready';
  if (status === 'completed') return 'settled';
  if (status === 'accepted' || status === 'preparing') return 'waiting';
  return 'pending';
}

router.post('/hub/login', async (req, res) => {
  try {
    const result = await loginKashierHub({
      username: req.body?.username,
      pin: req.body?.pin || req.body?.password,
    });
    return res.json(result);
  } catch (error) {
    return res.status(401).json({ message: error?.message || 'تعذر تسجيل الدخول.' });
  }
});

router.get('/hub/orders', async (req, res) => {
  try {
    if (!requireHub(req, res)) return;
    const items = await listDeskOrders({ limit: 120 });
    const rows = (items || [])
      .filter((order) => String(order.merchantPhone || '').trim())
      .map((order) => ({
        id: order.id,
        orderNumber: order.orderNumber || '',
        customerName: order.customerNameAr || order.customerNameEn || '',
        customerPhone: order.customerPhone || order.phone || '',
        merchantName: order.merchantStoreName || order.merchantPhone || '',
        merchantPhone: order.merchantPhone || '',
        kind: order.isRestaurantOrder ? 'restaurant' : 'store',
        statusKey: order.statusKey || 'pending',
        deliveryStatusKey: order.deliveryStatusKey || '',
        phase: deskPhase(order),
        total: Number(order.price || 0),
        createdAt: order.createdAt || '',
        items: (order.lineItems || []).map((item) => ({
          name: String(item.nameAr || item.name || item.nameEn || 'صنف'),
          quantity: Number(item.quantity || 1),
          unitPrice: Number(item.price || item.unitPrice || 0),
        })),
      }));
    return res.json(rows);
  } catch (error) {
    console.error('kashier hub orders error:', error);
    return res.status(500).json({ message: error?.message || 'تعذر تحميل الطلبات.' });
  }
});

router.put('/hub/orders/:id/status', async (req, res) => {
  try {
    if (!requireHub(req, res)) return;
    const action = String(req.body?.action || '').trim();
    const statusKey =
      action === 'accept'
        ? 'accepted'
        : action === 'reject'
          ? 'rejected'
          : action === 'ready'
            ? 'ready_handoff'
            : action === 'handover'
              ? 'courier_picked'
              : action === 'cash'
                ? 'completed'
                : '';
    if (!statusKey) return res.status(400).json({ message: 'الإجراء غير معروف.' });
    const direct = action === 'ready' || action === 'handover' || action === 'cash';
    const order = await deskUpdateOrderStatus(req.params.id, {
      statusKey,
      deliveryStatusKey: direct ? '' : undefined,
      adminNote:
        action === 'reject'
          ? 'رفض من كاشير الغيث'
          : action === 'ready'
            ? 'جاهز للتسليم المباشر'
            : action === 'handover'
              ? 'استلم المندوب الطلب مباشرة'
              : action === 'cash'
                ? 'استلام نقدي من المندوب'
                : undefined,
      statusAr:
        action === 'ready'
          ? 'جاهز لتسليم المندوب'
          : action === 'handover'
            ? 'استلم المندوب الطلب'
            : action === 'cash'
              ? 'تم استلام المبلغ'
              : undefined,
      statusEn:
        action === 'ready'
          ? 'Ready to hand to courier'
          : action === 'handover'
            ? 'Courier received the order'
            : action === 'cash'
              ? 'Cash received from courier'
              : undefined,
    });
    return res.json({ id: order.id, statusKey: order.statusKey, deliveryStatusKey: order.deliveryStatusKey || '' });
  } catch (error) {
    console.error('kashier hub status error:', error);
    return res.status(500).json({ message: error?.message || 'تعذر تحديث الطلب.' });
  }
});

router.post('/hub/orders', async (req, res) => {
  try {
    if (!requireHub(req, res)) return;
    const body = req.body || {};
    const customerPhone = String(body.customerPhone || '').trim();
    const merchantPhone = String(body.merchantPhone || '').trim();
    const items = Array.isArray(body.items) ? body.items : [];
    if (!customerPhone || !merchantPhone || items.length === 0) {
      return res.status(400).json({ message: 'أدخل هاتف الزبون ومتجراً ومنتجاً واحداً على الأقل.' });
    }
    const total = items.reduce(
      (sum, item) => sum + Number(item.unitPrice || item.price || 0) * Number(item.quantity || 1),
      0,
    );
    const id = `kashier-${Date.now()}`;
    const order = {
      id,
      orderNumber: String(Date.now()).slice(-6),
      statusKey: 'pending',
      statusAr: 'بانتظار الموافقة',
      statusEn: 'Pending',
      customerNameAr: String(body.customerName || '').trim(),
      customerPhone,
      merchantPhone,
      merchantStoreName: String(body.merchantName || '').trim(),
      isRestaurantOrder: body.kind === 'restaurant',
      price: total,
      itemsSubtotalIqd: total,
      paymentMethodAr: 'نقداً',
      source: 'kashier',
      items: items.map((item) => ({
        id: String(item.productId || item.id || ''),
        nameAr: String(item.name || ''),
        quantity: Number(item.quantity || 1),
        price: Number(item.unitPrice || item.price || 0),
      })),
      lineItems: items.map((item) => ({
        id: String(item.productId || item.id || ''),
        nameAr: String(item.name || ''),
        quantity: Number(item.quantity || 1),
        price: Number(item.unitPrice || item.price || 0),
      })),
    };
    await saveCustomerOrder(customerPhone, { order, merchant_phone: merchantPhone });
    return res.json({ id, total });
  } catch (error) {
    console.error('kashier hub create error:', error);
    return res.status(500).json({ message: error?.message || 'تعذر إنشاء الطلب.' });
  }
});

// ── متجر بعدة موظفين: المدير = صاحب المتجر (جلسة عادية)، الموظف = توكن كاشير ──

/** الموظف الحالي، أو null إن كان المدير. */
function staffOf(req) {
  const staff = req.kashierStaff;
  return staff && staff.staffId && staff.staffId !== 'hub' ? staff : null;
}

function sendError(res, error, label) {
  const status = Number(error?.status) || (/not allowed/i.test(String(error?.message || '')) ? 403 : 500);
  if (status >= 500) console.error(`kashier ${label} error:`, error);
  const body = { message: error?.message || 'تعذّر تنفيذ الطلب.' };
  if (error?.code && status < 500) body.code = error.code;
  if (error?.details && status < 500) body.details = error.details;
  return res.status(status).json(body);
}

function requireManager(req, res) {
  if (req.kashierStaff) {
    res.status(403).json({ message: 'هذه الصفحة للمدير فقط.' });
    return false;
  }
  return true;
}

/** إدخال المنتجات واستلام البضاعة: المدير أو موظف الإدخال. */
function requireProductEditor(req, res) {
  const staff = staffOf(req);
  if (staff && staff.role !== 'stock') {
    res.status(403).json({ message: 'إدخال المنتجات للمدير وموظف الإدخال فقط.' });
    return false;
  }
  return true;
}

// موظف الإدخال يرى المنتجات فقط: لا بيع ولا طلبات ولا تقارير.
const STOCK_ROLE_PATHS = [
  /^\/me\/?$/,
  /^\/products(\/.*)?$/,
  /^\/stock-alerts\/?$/,
  /^\/notices(\/.*)?$/,
  /^\/storefront(\/sections)?\/?$/,
  /^\/suppliers\/?$/,
  /^\/scale\/bridge-(catalog|report)\/?$/,
  /^\/purchases(\/.*)?$/,
  /^\/partners(\/[^/]+\/(products|moves))?\/?$/,
  /^\/partner-products\/[^/]+(\/stock)?\/?$/,
];

// توكن الموظف يبطل فوراً عند إيقافه أو تغيير كلمة مروره.
router.use(async (req, res, next) => {
  const staff = req.kashierStaff;
  if (!staff || staff.staffId === 'hub') return next();
  try {
    await market.assertStaffTokenValid({
      staffId: staff.staffId,
      iat: staff.iat,
      merchantPhone: req.authPhone,
    });
    return next();
  } catch (error) {
    return sendError(res, error, 'staff token');
  }
});

router.use((req, res, next) => {
  const staff = staffOf(req);
  if (staff?.role === 'stock' && !STOCK_ROLE_PATHS.some((re) => re.test(req.path))) {
    return res.status(403).json({ message: 'هذا الحساب لإدخال المنتجات فقط.' });
  }
  return next();
});

router.post('/login', async (req, res) => {
  let lockKey = '';
  try {
    const { resolvePhoneKey } = require('../supabase_repo/common');
    const merchantPhone = await resolvePhoneKey(req.body?.merchantPhone || req.body?.phone || '');
    lockKey = market.loginLockKey(merchantPhone, req.body?.username);
    market.assertNotLocked(lockKey);
    const result = await loginKashierStaff({
      merchantPhone,
      username: req.body?.username,
      pin: req.body?.password ?? req.body?.pin,
    });
    market.clearLoginFailures(lockKey);
    return res.json(result);
  } catch (error) {
    if (error?.code === 'BAD_CREDENTIALS' && lockKey) market.recordLoginFailure(lockKey);
    const status = Number(error?.status) || 401;
    return res.status(status).json({ message: error?.message || 'تعذر تسجيل الدخول.' });
  }
});

router.get('/me', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    return res.json({
      merchantPhone: store.phone,
      storeName: store.storeName,
      appName: store.appName,
      selfManagedOrders: store.selfManaged,
      role: staff ? (staff.role === 'stock' ? 'stock' : 'cashier') : 'manager',
      staff: staff
        ? { id: staff.staffId, displayName: staff.displayName || '' }
        : null,
    });
  } catch (error) {
    return sendError(res, error, 'me');
  }
});

function staffDepartment(req) {
  return String(req.kashierStaff?.department || req.query.department || '').trim();
}

function filterByDepartment(items, department, pick) {
  if (!department || department === 'both' || department === 'catalog' || department === 'manager') {
    return items;
  }
  return items.filter((item) => pick(item, department));
}

async function storeOrders(phone) {
  const store = await market.getStore(phone);
  return getMerchantIncomingOrders(phone, { selfManaged: store?.selfManaged === true });
}

router.get('/ops/snapshot', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const [orders, products, inbox] = await Promise.all([
      storeOrders(phone),
      getMerchantProducts(phone),
      getChatInbox(phone),
    ]);
    const mapped = orders.map(readOrderMeta);
    const lowStock = (products || []).filter((p) => Number(p.stock_quantity ?? 0) <= 5).length;
    const unreadChats = (inbox || []).reduce((sum, t) => sum + Number(t.unread_count || 0), 0);
    return res.json({
      pendingOrders: mapped.filter((o) => o.statusKey === 'pending').length,
      preparingOrders: mapped.filter((o) => ['accepted', 'preparing'].includes(o.statusKey)).length,
      awaitingCourier: mapped.filter(
        (o) => o.statusKey === 'delivering' && o.deliveryStatusKey === 'waiting',
      ).length,
      unreadChats,
      lowStockCount: lowStock,
    });
  } catch (error) {
    return sendError(res, error, 'ops snapshot');
  }
});

router.get('/orders', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    await market.requirePosStore(phone);
    const staff = staffOf(req);
    const status = String(req.query.status || '').trim();
    const rows = await storeOrders(phone);
    let mapped = rows.map(readOrderMeta);
    mapped = filterByDepartment(mapped, staffDepartment(req), (o, dept) =>
      orderTouchesDepartment(o, dept),
    );
    mapped = mapped.filter((o) => market.visibleToStaff(o, staff));
    if (status) mapped = mapped.filter((o) => o.statusKey === status);
    return res.json(mapped.slice(0, 150).map(({ payload, ...rest }) => rest));
  } catch (error) {
    return sendError(res, error, 'orders');
  }
});

/** يقرأ طلب المتجر ويتأكد أن المستخدم يحق له التصرف فيه. */
async function loadActionableOrder(phone, orderId, staff, kind) {
  const rows = await storeOrders(phone);
  const row = rows.find((r) => String(r.id) === orderId);
  if (!row) throw Object.assign(new Error('الطلب غير موجود.'), { status: 404 });
  const order = readOrderMeta(row);
  market.assertCanActOnOrder(order, staff, kind);
  return order;
}

const TAKE_STATUSES = new Set(['accepted', 'rejected']);
const CONTINUE_STATUSES = new Set(['preparing', 'delivering']);

router.put('/orders/:id/status', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    const orderId = String(req.params.id || '').trim();
    const statusKey = String(req.body?.statusKey || '').trim();
    const take = TAKE_STATUSES.has(statusKey);
    if (!orderId || (!take && !CONTINUE_STATUSES.has(statusKey))) {
      return res.status(400).json({ message: 'حالة غير مسموحة.' });
    }

    const saved = await market.withOrderLock(orderId, async () => {
      await loadActionableOrder(phone, orderId, staff, take ? 'take' : 'continue');
      const updates = { statusKey };
      const note = req.body?.note ?? req.body?.noteAr;
      if (note !== undefined) updates.noteAr = note;
      if (take) updates.handledBy = market.actorStamp(staff);
      if (statusKey === 'accepted') {
        updates.statusAr = 'مقبول — قيد التجهيز';
        updates.statusEn = 'Accepted';
        updates.merchantDecisionAt = new Date().toISOString();
      } else if (statusKey === 'rejected') {
        updates.statusAr = 'مرفوض';
        updates.statusEn = 'Rejected';
        updates.merchantDecisionAt = new Date().toISOString();
      } else if (statusKey === 'preparing') {
        updates.statusAr = 'قيد التجهيز';
        updates.statusEn = 'Preparing';
      } else if (statusKey === 'delivering') {
        updates.statusAr = 'جاهز — بانتظار المندوب';
        updates.statusEn = 'Ready for delivery';
      }
      return updateIncomingOrderStatus(phone, orderId, updates, { selfManaged: store.selfManaged });
    });
    const { payload, ...order } = readOrderMeta(saved);
    return res.json(order);
  } catch (error) {
    return sendError(res, error, 'order status');
  }
});

/** نقص صنف: تعديل الطلب بانتظار موافقة الزبون (يُحسب على من عدّله). */
router.post('/orders/:id/adjust', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    const orderId = String(req.params.id || '').trim();
    const body = req.body || {};
    const lineItems = Array.isArray(body.lineItems) ? body.lineItems : [];
    if (!lineItems.length) return res.status(400).json({ message: 'يجب أن يبقى صنف واحد على الأقل.' });
    const saved = await market.withOrderLock(orderId, async () => {
      await loadActionableOrder(phone, orderId, staff, 'take');
      return updateIncomingOrderStatus(
        phone,
        orderId,
        {
          statusKey: 'adjustment_pending',
          statusAr: 'بانتظار موافقة الزبون',
          statusEn: 'Waiting customer approval',
          handledBy: market.actorStamp(staff),
          lineItems,
          price: body.price,
          itemsCount: body.itemsCount,
          itemsNameAr: body.itemsNameAr,
          itemsNameEn: body.itemsNameEn,
          itemsSubtotalIqd: body.itemsSubtotalIqd,
          originalPrice: body.originalPrice,
          promoDiscountIqd: body.promoDiscountIqd,
          noteAr: body.noteAr,
          noteEn: body.noteEn,
          merchantDecisionAt: new Date().toISOString(),
        },
        { selfManaged: store.selfManaged },
      );
    });
    const { payload, ...order } = readOrderMeta(saved);
    return res.json(order);
  } catch (error) {
    return sendError(res, error, 'order adjust');
  }
});

/** المدير ينقل طلباً إلى موظف آخر (مثلاً عند غياب الموظف). */
router.post('/orders/:id/assign', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    const store = await market.requirePosStore(phone);
    const orderId = String(req.params.id || '').trim();
    const target = (await market.listStaff(phone)).find(
      (s) => s.id === String(req.body?.staffId || '') && s.isActive,
    );
    if (!target) return res.status(400).json({ message: 'اختر موظفاً فعّالاً.' });
    const saved = await market.withOrderLock(orderId, async () => {
      const order = await loadActionableOrder(phone, orderId, null, 'continue');
      // بعد خروج الطلب مع المندوب لا يُنقل — وتجنّب إعادة ضبط المندوب.
      if (!['pending', 'adjustment_pending', 'accepted', 'preparing'].includes(order.statusKey)) {
        throw Object.assign(new Error('لا يمكن نقل الطلب بعد تجهيزه.'), { status: 409 });
      }
      return updateIncomingOrderStatus(
        phone,
        orderId,
        {
          statusKey: order.statusKey,
          handledBy: { staffId: target.id, name: target.displayName, at: new Date().toISOString(), assignedByManager: true },
        },
        { selfManaged: store.selfManaged },
      );
    });
    const { payload, ...order } = readOrderMeta(saved);
    return res.json(order);
  } catch (error) {
    return sendError(res, error, 'order assign');
  }
});

router.post('/orders/:id/ticket-ready', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const orderId = String(req.params.id || '').trim();
    const department = String(req.body?.department || staffDepartment(req) || '').trim();
    if (!orderId || !department) {
      return res.status(400).json({ message: 'department is required.' });
    }
    const rows = await getMerchantIncomingOrders(phone);
    const found = rows.map(readOrderMeta).find((o) => o.id === orderId);
    if (!found) return res.status(404).json({ message: 'الطلب غير موجود.' });

    const tickets = { ...(found.posTickets || {}) };
    if (!Object.keys(tickets).length) {
      for (const item of found.items || []) {
        const itemDept = String(item.posDepartment || '').trim();
        if (itemDept && !tickets[itemDept]) tickets[itemDept] = { status: 'pending' };
      }
    }
    tickets[department] = {
      ...(tickets[department] || {}),
      status: 'ready',
      readyAt: new Date().toISOString(),
    };
    const nextOrder = {
      ...found,
      posTickets: tickets,
      posEnabled: true,
      statusKey: found.statusKey === 'pending' ? 'accepted' : found.statusKey,
    };
    const ready = allPosTicketsReady(nextOrder);
    const updates = {
      posTickets: tickets,
      statusKey: ready ? 'delivering' : (nextOrder.statusKey || 'accepted'),
      statusAr: ready ? 'جاهز للتوصيل' : 'قيد التجهيز',
      statusEn: ready ? 'Ready for Delivery' : 'Preparing',
    };
    if (ready) {
      updates.deliveryStatusKey = 'waiting';
      updates.deliveryStatusAr = 'بانتظار مندوب';
      updates.deliveryStatusEn = 'Waiting for courier';
    }
    const saved = await updateIncomingOrderStatus(phone, orderId, updates);
    return res.json({ ...readOrderMeta(saved), posTickets: tickets, readyForCourier: ready });
  } catch (error) {
    console.error('kashier ticket-ready error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to mark ticket ready.' });
  }
});

router.post('/orders/:id/settle-cod', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    const orderId = String(req.params.id || '').trim();
    const row = await market.withOrderLock(orderId, async () => {
      await loadActionableOrder(phone, orderId, staff, 'continue');
      return updateIncomingOrderStatus(
        phone,
        orderId,
        { statusKey: 'completed', statusAr: 'مكتمل', statusEn: 'Completed', codConfirmed: true },
        { selfManaged: store.selfManaged },
      );
    });
    const { payload, ...order } = readOrderMeta(row);
    return res.json(order);
  } catch (error) {
    return sendError(res, error, 'settle');
  }
});

router.get('/products', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const q = String(req.query.q || '').trim().toLowerCase();
    const marketStore = await market.getStore(phone);
    if (marketStore?.selfManaged) {
      // مزامنة الكاشير: ?sync=1 كل المنتجات، و?since=<وقت> ما تغيّر بعده فقط.
      if (req.query.sync !== undefined || req.query.since !== undefined) {
        return res.json(await market.syncStoreProducts(phone, req.query.since ? String(req.query.since) : ''));
      }
      // ماركت الغيث (نسخ الكاشير القديمة): كل المنتجات مع الباركود وحالة النشر في التطبيق.
      return res.json(await market.listStoreProducts(phone));
    }
    const rows = await getMerchantProducts(phone);
    let mapped = (rows || []).map(mapProductRow);
    mapped = filterByDepartment(mapped, staffDepartment(req), (p, dept) => {
      const itemDept = departmentFromSubCategory(p.subCategory);
      return !itemDept || itemDept === dept;
    });
    if (q) {
      mapped = mapped.filter(
        (p) =>
          p.nameAr.toLowerCase().includes(q) ||
          p.barcode.toLowerCase().includes(q) ||
          p.category.toLowerCase().includes(q),
      );
    }
    return res.json(mapped.slice(0, 500));
  } catch (error) {
    return sendError(res, error, 'products');
  }
});

router.put('/products', async (_req, res) => {
  return res.status(403).json({
    message: 'إضافة المنتجات تتم حصراً من تطبيق التاجر مع صورة لكل منتج.',
  });
});

/** منتج جديد بالباركود (أو بباركود يولّده النظام). بدون صورة يبقى معلّقاً في التطبيق. */
router.post('/products', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    const { saveMerchantProduct } = require('../supabase_repo/merchants');
    const actor = market.actorOf(staffOf(req));
    const product = await market.createProduct(phone, req.body || {}, saveMerchantProduct, actor);
    await market.recordInventoryAdjustment(phone, product, Number(product.stockQuantity || 0), actor, 'إضافة مخزون خارج قائمة شراء').catch((err) => console.error('accounting inventory adjustment:', err?.message || err));
    return res.json(product);
  } catch (error) {
    return sendError(res, error, 'product create');
  }
});

/** استلام بضاعة: تُضاف الكمية لمخزون منتج موجود. */
router.post('/products/:id/receive', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    const actor = market.actorOf(staffOf(req));
    const result = await market.receiveStock(phone, req.params.id, req.body?.quantity, { expiresOn: req.body?.expiresOn, actor });
    await market.recordInventoryAdjustment(phone, result.product, result.added, actor, 'استلام خارج قائمة شراء').catch((err) => console.error('accounting inventory adjustment:', err?.message || err));
    return res.json(result);
  } catch (error) {
    return sendError(res, error, 'product receive');
  }
});

/** تعديل الاسم والسعر والكمية والباركود والتوفر لمنتج موجود. */
router.put('/products/:id', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    return res.json(
      await market.updateProduct(phone, req.params.id, req.body || {}, market.actorOf(staffOf(req))),
    );
  } catch (error) {
    return sendError(res, error, 'product update');
  }
});

router.put('/products/:id/quantity-wholesale', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone || !requireManager(req, res)) return;
    return res.json(await market.saveQuantityWholesale(phone, req.params.id, req.body || {}));
  } catch (error) { return sendError(res,error,'quantity wholesale'); }
});

router.post('/products/:id/generate-barcode', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone || !requireProductEditor(req, res)) return;
    const store = await market.requirePosStore(phone);
    await market.getStoreProduct(store.phone, req.params.id);
    // اقتراح باركود فقط؛ الحفظ من بطاقة المنتج بعد موافقة الموظف.
    return res.json({ barcode: await market.generateFreeBarcode(store) });
  } catch (error) { return sendError(res, error, 'generate product barcode'); }
});

/** صورة المنتج: من حاسوب الكاشير أو من هاتف موظف الإدخال/المدير. */
router.post('/products/:id/image', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    const base64 = req.body?.imageBase64 ?? req.body?.image_base64;
    return res.json(
      await market.setProductImage(phone, req.params.id, base64, market.actorOf(staffOf(req))),
    );
  } catch (error) {
    return sendError(res, error, 'product image');
  }
});

/** البيع بالوزن: رقم الصنف في ميزان الباركود (فارغ = بالقطعة). */
router.put('/products/:id/scale', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    return res.json(
      await market.setScaleCode(phone, req.params.id, req.body?.scaleCode, market.actorOf(staffOf(req))),
    );
  } catch (error) {
    return sendError(res, error, 'product scale');
  }
});

/** تواريخ انتهاء صلاحية المنتج: [{on, qty}]. */
router.put('/products/:id/expiry', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    return res.json(await market.setExpiryBatches(phone, req.params.id, req.body?.batches));
  } catch (error) {
    return sendError(res, error, 'product expiry');
  }
});

/** عرض خصم (المدير): { kind: 'percent'|'amount', value, endsOn? }. */
router.post('/products/:id/offer', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.setOffer(phone, req.params.id, req.body || {}, market.actorOf(null)));
  } catch (error) {
    return sendError(res, error, 'offer set');
  }
});

router.delete('/products/:id/offer', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.endOffer(phone, req.params.id, market.actorOf(null)));
  } catch (error) {
    return sendError(res, error, 'offer end');
  }
});

// ── الإشعارات: لكل دور ما يخصه، وحالة القراءة لكل مستخدم ──

router.get('/notices', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    const notices = await market.listNotices(phone, staff);
    // مواعيد تسديد قوائم الشراء الآجلة: للمدير فقط.
    if (!staff) {
      try {
        notices.duePayments = await purchases.duePayments(phone);
      } catch (dueError) {
        console.error('kashier due payments error:', dueError?.message || dueError);
        notices.duePayments = [];
      }
    }
    return res.json(notices);
  } catch (error) {
    return sendError(res, error, 'notices');
  }
});

router.post('/notices/seen', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    return res.json(await market.markNoticesSeen(phone, staffOf(req)));
  } catch (error) {
    return sendError(res, error, 'notices seen');
  }
});

// حد تنبيه «قارب على النفاد» العام للمتجر (حد كل منتج يُعدّل من PUT /products/:id).
router.get('/stock-alerts', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    return res.json({ defaultAt: store.stockAlerts.defaultAt, expiryWarnDays: store.expiry.warnDays });
  } catch (error) {
    return sendError(res, error, 'stock alerts');
  }
});

router.put('/stock-alerts', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    const alerts = await market.saveStockAlerts(phone, {
      defaultAt: req.body?.defaultAt,
      expiryWarnDays: req.body?.expiryWarnDays,
    });
    return res.json({ defaultAt: alerts.defaultAt, expiryWarnDays: alerts.expiryWarnDays });
  } catch (error) {
    return sendError(res, error, 'stock alerts save');
  }
});

// حد التحوّل لسعر الجملة: عندما يصل مجموع السلة بسعر المفرد إليه (المدير يعدّله).
router.get('/pricing', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    return res.json(await market.getPricingSettings(phone));
  } catch (error) {
    return sendError(res, error, 'pricing');
  }
});

router.put('/pricing', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.savePricingSettings(phone, { wholesaleAt: req.body?.wholesaleAt }));
  } catch (error) {
    return sendError(res, error, 'pricing save');
  }
});

// ── واجهة «مواد غذائية» في التطبيق: أقسام المنتجات ووقت التوصيل ──

router.get('/storefront', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    return res.json(await market.getStorefront(phone));
  } catch (error) {
    return sendError(res, error, 'storefront');
  }
});

/** فئات المنتجات بالترتيب: { sections: [{id?, nameAr}] } (المدير أو موظف الإدخال). */
router.put('/storefront/sections', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    return res.json(await market.saveSections(phone, req.body?.sections, market.actorOf(staffOf(req))));
  } catch (error) {
    return sendError(res, error, 'storefront sections');
  }
});

/** فئة جديدة من نموذج المنتج: { nameAr } → الفئات + sectionId (المدير أو موظف الإدخال). */
router.post('/storefront/sections', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireProductEditor(req, res)) return;
    return res.json(
      await market.addSection(phone, req.body?.nameAr, market.actorOf(staffOf(req)), req.body?.department),
    );
  } catch (error) {
    return sendError(res, error, 'storefront section add');
  }
});

/** وقت التوصيل بالدقائق: { min, max } — min فارغ يخفيه (المدير). */
router.put('/storefront/delivery', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.saveDelivery(phone, { min: req.body?.min, max: req.body?.max }));
  } catch (error) {
    return sendError(res, error, 'storefront delivery');
  }
});

// ── قوائم الشراء من التجار (المدير وموظف الإدخال؛ الدفعات وإعادة الفتح للمدير) ──

function purchaseRoute(method, path, handler, { manager = false } = {}) {
  router[method](path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      if (!requireProductEditor(req, res)) return;
      if (manager && !requireManager(req, res)) return;
      return res.json(await handler(phone, req, market.actorOf(staffOf(req))));
    } catch (error) {
      return sendError(res, error, `purchases ${method} ${path}`);
    }
  });
}

router.post('/ai/agent', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    await market.requirePosStore(phone);
    return res.json(await require('../supabase_repo/kashier_invoice_ai').planCashierAction(req.body || {}));
  } catch (error) { return sendError(res, error, 'cashier agent'); }
});
router.post('/ai/inspect', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    await market.requirePosStore(phone);
    return res.json(await require('../supabase_repo/kashier_invoice_ai').inspectCashierImage(req.body || {}));
  } catch (error) { return sendError(res, error, 'cashier image'); }
});
router.post('/ai/photo', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone || !requireProductEditor(req, res)) return;
    await market.requirePosStore(phone);
    return res.json(await require('../supabase_repo/kashier_invoice_ai').matchProductPhoto(req.body || {}));
  } catch (error) { return sendError(res, error, 'cashier product photo'); }
});
purchaseRoute('get', '/products/:id/latest-receipt', (phone, req) => purchases.latestReceiptQuantity(phone, req.params.id));
purchaseRoute('post', '/products/:id/grid-authorize', (phone, req) => purchases.authorizeCatalogEdit(phone, req.params.id));
purchaseRoute('put', '/products/:id/grid', (phone, req, actor) => purchases.updateCatalogGrid(phone, req.params.id, req.body || {}, actor));
purchaseRoute('get', '/accounting', (phone, req) => accounting.report(phone, req.query || {}), { manager: true });
purchaseRoute('post', '/accounting/entries', (phone, req, actor) => accounting.postEntry(phone, req.body || {}, actor), { manager: true });
purchaseRoute('post', '/accounting/reversals', (phone, req, actor) => accounting.reverseEntry(phone, req.body || {}, actor), { manager: true });
const labelPrint = require('../supabase_repo/kashier_label_print');
purchaseRoute('get', '/label-print/device', phone => labelPrint.deviceStatus(phone), { manager: true });
purchaseRoute('post', '/label-print/pair', (phone, req) => labelPrint.pair(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/label-print/unpair', (phone, req) => labelPrint.unpair(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/label-print/jobs', (phone, req) => labelPrint.queue(phone, req.body || {}), { manager: true });
purchaseRoute('get', '/label-print/jobs/:id', (phone, req) => labelPrint.status(phone, req.params.id), { manager: true });
for (const [path, handler] of [['/label-print/claim', 'claim'], ['/label-print/report', 'report']]) {
  router.post(path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      return res.json(await labelPrint[handler](phone, req.body || {}));
    } catch (error) { return sendError(res, error, 'label print bridge'); }
  });
}
const receiptPrint = require('../supabase_repo/kashier_receipt_print');
purchaseRoute('get', '/receipt-print/device', phone => receiptPrint.deviceStatus(phone), { manager: true });
purchaseRoute('post', '/receipt-print/pair', (phone, req) => receiptPrint.pair(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/receipt-print/unpair', (phone, req) => receiptPrint.unpair(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/receipt-print/jobs', (phone, req) => receiptPrint.queue(phone, req.body || {}), { manager: true });
purchaseRoute('get', '/receipt-print/jobs/:id', (phone, req) => receiptPrint.status(phone, req.params.id), { manager: true });
for (const [path, handler] of [['/receipt-print/claim', 'claim'], ['/receipt-print/report', 'report']]) {
  router.post(path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      return res.json(await receiptPrint[handler](phone, req.body || {}));
    } catch (error) { return sendError(res, error, 'receipt print bridge'); }
  });
}
purchaseRoute('get', '/scale/next-code', (phone) => require('../supabase_repo/kashier_scale_bridge').suggestCode(phone), { manager: true });
purchaseRoute('get', '/scale/catalog', (phone) => require('../supabase_repo/kashier_scale_bridge').getCatalog(phone), { manager: true });
purchaseRoute('post', '/scale/pair', (phone, req) => require('../supabase_repo/kashier_scale_bridge').pair(phone, req.body?.serial), { manager: true });
purchaseRoute('post', '/scale/unpair', (phone) => require('../supabase_repo/kashier_scale_bridge').unpair(phone), { manager: true });
for (const [path, handler] of [['/scale/bridge-catalog', 'bridgeCatalog'], ['/scale/bridge-report', 'bridgeReport']]) {
  router.post(path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      return res.json(await require('../supabase_repo/kashier_scale_bridge')[handler](phone, req.body || {}));
    } catch (error) { return sendError(res, error, 'scale bridge'); }
  });
}
purchaseRoute('get', '/suppliers', (phone) => purchases.listSuppliers(phone));
purchaseRoute('post', '/suppliers/:id/edit-authorize', (phone, req) => purchases.authorizeSupplierEdit(phone, req.params.id, req.body || {}));
purchaseRoute('put', '/suppliers/:id', (phone, req) => purchases.updateSupplier(phone, req.params.id, req.body || {}));
purchaseRoute('get', '/suppliers/:id/delete-preview', (phone, req) => purchases.previewSupplierDeletion(phone, req.params.id), { manager: true });
purchaseRoute('delete', '/suppliers/:id', (phone, req) => purchases.deleteSupplier(phone, req.params.id, req.body || {}), { manager: true });
purchaseRoute('get', '/purchases', (phone, req) =>
  purchases.listPurchases(phone, { supplierId: req.query.supplierId, status: req.query.status }),
);
purchaseRoute('post', '/purchases', (phone, req, actor) => purchases.createPurchase(phone, req.body || {}, actor));
purchaseRoute('post', '/purchases/merge/preview', (phone, req) => purchases.previewProductMerge(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/purchases/merge/apply', (phone, req, actor) => purchases.applyProductMerge(phone, req.body || {}, actor), { manager: true });
purchaseRoute('get', '/purchases/merge/:id', (phone, req) => purchases.getProductMerge(phone, req.params.id), { manager: true });
purchaseRoute('post', '/purchases/batch/preview', (phone, req) => purchases.previewPurchaseBatch(phone, req.body || {}), { manager: true });
purchaseRoute('post', '/purchases/batch/apply', (phone, req, actor) => {
  const { saveMerchantProduct } = require('../supabase_repo/merchants');
  return purchases.applyPurchaseBatch(phone, req.body || {}, actor, saveMerchantProduct, { background: true });
}, { manager: true });
purchaseRoute('post', '/purchases/batch/apply-direct', (phone, req, actor) => {
  const { saveMerchantProduct } = require('../supabase_repo/merchants');
  return purchases.applyPurchaseBatch(phone, req.body || {}, actor, saveMerchantProduct, { background: true, directManager: true });
}, { manager: true });
purchaseRoute('post', '/purchases/batch/reconcile', (phone, req, actor) => purchases.reconcilePurchaseBatches(phone, req.body || {}, actor), { manager: true });
purchaseRoute('get', '/purchases/batch/:id', (phone, req) => purchases.getPurchaseBatch(phone, req.params.id), { manager: true });
purchaseRoute('get', '/purchases/price-check', (phone, req) =>
  purchases.priceCheck(phone, req.query.productId, req.query.cost),
);
purchaseRoute('post', '/purchases/ai/analyze', async (phone, req) => {
  await market.requirePosStore(phone);
  return require('../supabase_repo/kashier_invoice_ai').analyzeInvoice(req.body?.image);
});
purchaseRoute('post', '/purchases/ai/clarify', async (phone, req) => {
  await market.requirePosStore(phone);
  return require('../supabase_repo/kashier_invoice_ai').clarifyInvoice(req.body || {});
});
purchaseRoute('delete', '/purchases/:id', (phone, req, actor) => purchases.deletePurchase(phone, req.params.id, req.body || {}, actor));
purchaseRoute('get', '/purchases/:id', (phone, req) => purchases.getPurchase(phone, req.params.id));
// طريقة الدفع وموعد التسديد تغيّر ديون التاجر: للمدير فقط.
purchaseRoute('put', '/purchases/:id', (phone, req) => purchases.updatePurchase(phone, req.params.id, req.body || {}), {
  manager: true,
});
purchaseRoute('post', '/purchases/:id/close', (phone, req) => purchases.setPurchaseStatus(phone, req.params.id, 'closed'));
purchaseRoute(
  'post',
  '/purchases/:id/reopen',
  (phone, req) => purchases.setPurchaseStatus(phone, req.params.id, 'open'),
  { manager: true },
);
purchaseRoute('post', '/purchases/:id/items', (phone, req, actor) => {
  const { saveMerchantProduct } = require('../supabase_repo/merchants');
  return purchases.addPurchaseItem(phone, req.params.id, req.body || {}, actor, saveMerchantProduct);
});
purchaseRoute('post', '/purchases/:id/edit-authorize', (phone, req) => purchases.authorizePurchaseEdit(phone, req.params.id));
purchaseRoute('put', '/purchases/:id/items/:itemId/details', (phone, req, actor) => purchases.updatePurchaseItemDetails(phone, req.params.id, req.params.itemId, req.body || {}, actor));
purchaseRoute('put', '/purchases/:id/items/:itemId/expiry', async (phone, req) => {
  await purchases.authorizePurchaseEdit(phone, req.params.id);
  return purchases.completePurchaseItemExpiry(phone, req.params.id, req.params.itemId, req.body || {});
});
purchaseRoute('delete', '/purchases/:id/items/:itemId', (phone, req, actor) =>
  purchases.removePurchaseItem(phone, req.params.id, req.params.itemId, req.body || {}, actor),
);
/** حذف منتج أُضيف بالخطأ (المدير). */
purchaseRoute('delete', '/products/:id', (phone, req, actor) => purchases.deleteProduct(phone, req.params.id, actor), {
  manager: true,
});
purchaseRoute('post', '/products/:id/damage', (phone, req, actor) => market.recordDamage(phone, req.params.id, req.body, actor), {
  manager: true,
});
purchaseRoute('get', '/damage', (phone, req) => market.listDamage(phone, req.query), { manager: true });
purchaseRoute(
  'post',
  '/purchases/:id/payments',
  (phone, req, actor) => purchases.addPayment(phone, req.params.id, req.body || {}, actor),
  { manager: true },
);

const saleAdjustments = require('../supabase_repo/kashier_sale_adjustments');
router.post('/sales/discount-preview', async (req,res)=>{
 try{
  const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;
  const ids=(req.body?.items||[]).map(x=>x.productId||x.id);
  const products=await market.listStoreProductsByIds(phone,ids,{maintenance:false});
  return res.json(await saleAdjustments.previewSale(phone,staffOf(req),req.body||{},products));
 }catch(error){return sendError(res,error,'sale discount preview');}
});
router.get('/sales/last',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;return res.json(await saleAdjustments.lastSale(phone,staffOf(req)));}
 catch(error){return sendError(res,error,'last sale');}
});
router.get('/sales/:id/correction',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;return res.json(await saleAdjustments.correctionSale(phone,staffOf(req),req.params.id));}
 catch(error){return sendError(res,error,'sale correction detail');}
});
router.post('/sales/:id/correction/preview',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;return res.json(await saleAdjustments.previewCorrection(phone,staffOf(req),req.params.id,req.body||{}));}
 catch(error){return sendError(res,error,'sale correction preview');}
});
router.post('/sales/:id/correction/apply',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;return res.json(await saleAdjustments.commitCorrection(phone,staffOf(req),req.params.id,req.body||{}));}
 catch(error){return sendError(res,error,'sale correction apply');}
});
const saleEventDelivery = require('../supabase_repo/kashier_sale_event_delivery');
router.post('/sales/events/subscribe',async(req,res)=>{
  try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone||!requireManager(req,res))return;return res.json(await saleEventDelivery.subscribe(phone,req.body?.ownerId,req.body?.subscription));}
  catch(error){return res.status(400).json({message:'Callback verification or subscription failed.'});}
});
router.post('/sales/events/unsubscribe',async(req,res)=>{
  try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone||!requireManager(req,res))return;return res.json(await saleEventDelivery.unsubscribe(phone,req.body?.ownerId,req.body?.id));}
  catch(error){return res.status(400).json({message:'Unable to unsubscribe.'});}
});
router.get('/sales/events',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone||!requireManager(req,res))return;return res.json(await saleAdjustments.listEvents(phone,req.query));}
 catch(error){return sendError(res,error,'sale events');}
});
router.post('/sales', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    // أصناف البيع فقط — لا قائمة المنتجات كلها.
    const items = Array.isArray(req.body?.items) ? req.body.items : [];
    const ids = items.map((item) => item?.productId || item?.id);
    // منتجات الماركت ومنتجات المساهمين في نفس السلة.
    const [own, partnerItems] = await Promise.all([
      market.listStoreProductsByIds(phone, ids),
      partners.saleProducts(phone, ids),
    ]);
    const { sale, duplicate, stockApplied } = req.body?.discount || req.body?.atomicSale && !partnerItems.length
      ? await saleAdjustments.commitOwnedSale(phone,staff,req.body||{},[...own,...partnerItems])
      : await market.recordSale(phone, staff, req.body || {}, [...own, ...partnerItems]);
    let stock = null;
    if (!duplicate && !stockApplied) {
      const { decrementStockForPosSale } = require('../supabase_repo/merchants');
      try {
        stock = await decrementStockForPosSale(
          sale.items
            .filter((item) => !item.partnerId)
            .map((item) => ({ productId: item.productId, quantity: item.qty })),
        );
      } catch (stockError) {
        console.error('kashier sale stock error:', stockError?.message || stockError);
      }
      if (sale.partnersTotal > 0) await partners.decrementSaleStock(phone, sale);
      // نفدت قطع السعر القديم؟ يُطبّق سعر الدفعة الجديدة.
      market
        .getStore(phone)
        .then((store) => store && market.switchDuePrices(store))
        .catch((e) => console.error('kashier switch prices error:', e?.message || e));
    }
    if (!duplicate && stockApplied) market.getStore(phone).then(store => store && market.switchDuePrices(store)).catch(() => {});
    // بنود المساهمين (مرة واحدة لكل بيع): إن فشلت يعيد البرنامج الإرسال بنفس المعرّف.
    if (sale.partnersTotal > 0) await partners.recordSaleLines(phone, sale);
    return res.json({ ...sale, stock, duplicate });
  } catch (error) {
    return sendError(res, error, 'create sale');
  }
});

router.get('/sales/today', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    if (!staff || staff.role !== 'cashier') {
      return res.status(403).json({ message: 'سجل المبيعات اليومي لموظف المبيعات فقط.' });
    }
    const store = await market.requirePosStore(phone);
    const sales = await market.listSales(store.phone, { staffId: staff.staffId, all: true });
    return res.json(sales);
  } catch (error) {
    return sendError(res, error, 'list cashier daily sales');
  }
});

router.get('/sales/history',async(req,res)=>{
 try{
  const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;
  const staff=staffOf(req);if(!staff||staff.role!=='cashier')return res.status(403).json({message:'السجل لموظف المبيعات فقط.'});
  const store=await market.requirePosStore(phone),date=String(req.query.date||market.baghdadToday());
  if(!/^\d{4}-\d{2}-\d{2}$/.test(date)||date>market.baghdadToday())return res.status(400).json({message:'اختر تاريخاً صحيحاً.'});
  return res.json(await market.listSales(store.phone,{staffId:staff.staffId,from:date,to:date,all:true}));
 }catch(error){return sendError(res,error,'cashier sales history');}
});

router.get('/sales', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    const sales = await market.listSales(store.phone, {
      staffId: staff ? staff.staffId : String(req.query.staffId || '').trim() || undefined,
      from: req.query.from || req.query.date,
      to: req.query.to || req.query.date,
    });
    return res.json(sales);
  } catch (error) {
    return sendError(res, error, 'list sales');
  }
});

// ── استرجاع منتجات الماركت (المدير والكاشير في دوامه) ──

const invoiceReturns = require('../supabase_repo/kashier_invoice_returns');
router.get('/returns/invoices', async (req,res) => {
  try {
    const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;
    const staff=staffOf(req),store=await market.requirePosStore(phone);
    const date=String(req.query.date||market.baghdadToday());
    const sales=await market.listSales(store.phone,{staffId:staff?.staffId,from:date,to:date,all:true});
    return res.json(sales.filter(sale=>!sale.items.some(line=>line.partnerId)));
  } catch(error){return sendError(res,error,'return invoices');}
});
router.post('/returns/preview', async(req,res)=>{
  try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone)return;return res.json(await invoiceReturns.preview(phone,staffOf(req),req.body||{}));}
  catch(error){return sendError(res,error,'return preview');}
});

router.post('/returns', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    return res.json(await market.recordReturn(phone, staffOf(req), req.body || {}));
  } catch (error) {
    return sendError(res, error, 'return create');
  }
});

const returnCancellation = require('../supabase_repo/kashier_return_cancellation');
router.get('/returns/:id/cancellation',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone||!requireManager(req,res))return;return res.json(await returnCancellation.preview(phone,req.params.id));}
 catch(error){return sendError(res,error,'return cancellation preview');}
});
router.post('/returns/:id/cancellation',async(req,res)=>{
 try{const phone=requireOptionalAuthorizedPhone(req,res);if(!phone||!requireManager(req,res))return;return res.json(await returnCancellation.apply(phone,req.params.id,req.body||{}));}
 catch(error){return sendError(res,error,'return cancellation apply');}
});
router.get('/returns', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const store = await market.requirePosStore(phone);
    const staff = staffOf(req);
    return res.json(
      await market.listReturns(store.phone, {
        staffId: staff ? staff.staffId : String(req.query.staffId || '').trim() || undefined,
        from: req.query.from,
        to: req.query.to,
        includeCancelled: !staff && req.query.includeCancelled === 'true',
      }),
    );
  } catch (error) {
    return sendError(res, error, 'returns list');
  }
});

// ── المساهمون: المدير يدير الحسابات والتسويات، وموظف الإدخال يدخل منتجاتهم ──

function partnerRoute(method, path, handler, { manager = false } = {}) {
  router[method](path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      if (!requireProductEditor(req, res)) return;
      if (manager && !requireManager(req, res)) return;
      return res.json(await handler(phone, req, market.actorOf(staffOf(req))));
    } catch (error) {
      return sendError(res, error, `partners ${method} ${path}`);
    }
  });
}

partnerRoute('get', '/partners', (phone, req) => partners.listPartners(phone, { full: !staffOf(req) }));
// إضافة مساهم: المدير أو موظف الإدخال. تعديله ونسبته بعد ذلك للمدير فقط.
partnerRoute('post', '/partners', (phone, req, actor) => partners.createPartner(phone, req.body || {}, actor));
partnerRoute('put', '/partners/:id', (phone, req) => partners.updatePartner(phone, req.params.id, req.body || {}), {
  manager: true,
});
partnerRoute('get', '/partners/:id/products', (phone, req) => partners.listPartnerProducts(phone, req.params.id));
partnerRoute('post', '/partners/:id/products', (phone, req, actor) =>
  partners.createPartnerProduct(phone, req.params.id, req.body || {}, actor),
);
partnerRoute('get', '/partners/:id/moves', (phone, req) => partners.listMoves(phone, req.params.id));
partnerRoute('get', '/partners/:id/account', (phone, req) => partners.partnerAccount(phone, req.params.id), {
  manager: true,
});
partnerRoute('post', '/partners/:id/settle', (phone, req, actor) =>
  partners.settlePartner(phone, req.params.id, req.body || {}, actor),
  { manager: true },
);
partnerRoute('get', '/partners/:id/settlements', (phone, req) => partners.listSettlements(phone, req.params.id), {
  manager: true,
});
partnerRoute('get', '/partner-settlements/:id', (phone, req) => partners.getSettlement(phone, req.params.id), {
  manager: true,
});
partnerRoute('put', '/partner-products/:id', (phone, req) =>
  partners.updatePartnerProduct(phone, req.params.id, req.body || {}),
);
partnerRoute('post', '/partner-products/:id/stock', (phone, req, actor) =>
  partners.movePartnerStock(phone, req.params.id, req.body || {}, actor),
);

router.get('/chat/threads', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const inbox = await getChatInbox(phone);
    const storeThreads = (inbox || [])
      .filter((t) => String(t.thread_type || t.threadType || '') === 'store' || !t.thread_type)
      .map((t) => mapInboxThread(t, phone));
    return res.json(storeThreads.slice(0, 100));
  } catch (error) {
    console.error('kashier chat threads error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to load chats.' });
  }
});

router.get('/chat/:customerPhone/messages', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const customerPhone = String(req.params.customerPhone || '').trim();
    if (!customerPhone) {
      return res.status(400).json({ message: 'customerPhone is required.' });
    }
    // Store thread id is merchant phone; customer is the other party
    const rows = await getChatMessages('store', phone, phone, {
      otherPartyPhone: customerPhone,
      limit: 100,
    });
    const messages = (rows || []).map((m) => ({
      id: String(m.id),
      threadId: String(m.thread_id || phone),
      senderPhone: String(m.sender_phone || ''),
      content: String(m.content || ''),
      createdAt: String(m.created_at || ''),
      fromCustomer: String(m.sender_phone || '') !== String(phone),
    }));
    return res.json(messages);
  } catch (error) {
    console.error('kashier chat messages error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to load messages.' });
  }
});

router.post('/chat/:customerPhone/messages', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const customerPhone = String(req.params.customerPhone || '').trim();
    const content = String(req.body?.content || '').trim();
    if (!customerPhone || !content) {
      return res.status(400).json({ message: 'customerPhone and content are required.' });
    }
    const saved = await saveChatMessage({
      threadType: 'store',
      threadId: phone,
      senderPhone: phone,
      receiverPhone: customerPhone,
      content,
      senderName: req.body?.senderName || 'المتجر',
    });
    return res.json({
      id: String(saved.id),
      threadId: String(saved.thread_id || phone),
      senderPhone: String(saved.sender_phone || phone),
      content: String(saved.content || content),
      createdAt: String(saved.created_at || new Date().toISOString()),
      fromCustomer: false,
    });
  } catch (error) {
    console.error('kashier chat send error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to send message.' });
  }
});

// ── الدوام: لكل موظف دوام مستقل بصندوقه ──

router.get('/shift', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    if (!staff) return res.json(null);
    const store = await market.requirePosStore(phone);
    return res.json(await market.currentShiftSummary(store.phone, staff));
  } catch (error) {
    return sendError(res, error, 'shift');
  }
});

router.post('/shift/open', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    if (!staff) return res.status(403).json({ message: 'فتح النظام للموظفين فقط.' });
    return res.json(await market.openStaffShift(phone, staff, req.body?.openingCash));
  } catch (error) {
    return sendError(res, error, 'shift open');
  }
});

router.post('/shift/close', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    if (!staff) return res.status(403).json({ message: 'فتح النظام للموظفين فقط.' });
    const handover = require('../supabase_repo/kashier_handover');
    // تفاصيل الصندوق تُرجع لطباعة فاتورة الإغلاق.
    const row = await market.closeStaffShift(phone, staff, req.body?.closingCash, req.body?.notes);
    return res.json(handover.mapShift(row));
  } catch (error) {
    return sendError(res, error, 'shift close');
  }
});

// ── تسليم الصندوق للمدير وذمة الموظف ──

function handoverRoute(method, path, handler, { manager = true } = {}) {
  router[method](path, async (req, res) => {
    try {
      const phone = requireOptionalAuthorizedPhone(req, res);
      if (!phone) return;
      if (manager && !requireManager(req, res)) return;
      const handover = require('../supabase_repo/kashier_handover');
      return res.json(await handler(handover, phone, req, staffOf(req)));
    } catch (error) {
      return sendError(res, error, `handover ${method} ${path}`);
    }
  });
}

/** آخر إغلاق للموظف (إعادة طباعة فاتورته). */
handoverRoute(
  'get',
  '/shift/last-closed',
  (h, phone, req, staff) => (staff ? h.lastClosedShift(phone, staff) : null),
  { manager: false },
);
handoverRoute('get', '/shifts/:id', (h, phone, req, staff) => h.getShift(phone, staff, req.params.id), { manager: false });
handoverRoute('get', '/handovers', (h, phone, req) =>
  h.listHandovers(phone, { status: req.query.status, from: req.query.from, to: req.query.to }),
);
handoverRoute('post', '/handovers/:id/receive', (h, phone, req) =>
  h.receiveHandover(phone, req.params.id, req.body || {}, market.actorOf(null)),
);
handoverRoute('get', '/staff-debts', (h, phone) => h.listStaffDebts(phone));
handoverRoute('post', '/staff-debts/payments', (h, phone, req) => h.addDebtPayment(phone, req.body || {}, market.actorOf(null)));

/** تقرير الفترة: الموظف يرى نفسه فقط، والمدير يرى الجميع أو موظفاً محدداً. */
router.get('/reports', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const staff = staffOf(req);
    const report = await market.buildReport(phone, {
      staffId: staff ? staff.staffId : String(req.query.staffId || '').trim() || undefined,
      from: req.query.from,
      to: req.query.to,
    });
    return res.json(report);
  } catch (error) {
    return sendError(res, error, 'reports');
  }
});

// ── الموظفون: المدير وحده ينشئهم ويضع أسماءهم وكلمات مرورهم ──

router.get('/staff', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.listStaff(phone));
  } catch (error) {
    return sendError(res, error, 'staff list');
  }
});

router.post('/staff', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.createStaff(phone, req.body || {}));
  } catch (error) {
    return sendError(res, error, 'staff create');
  }
});

router.put('/staff/:id', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    if (!requireManager(req, res)) return;
    return res.json(await market.updateStaff(phone, req.params.id, req.body || {}));
  } catch (error) {
    return sendError(res, error, 'staff update');
  }
});

module.exports = router;



