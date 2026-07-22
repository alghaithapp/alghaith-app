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

function readOrderMeta(row) {
  const payload =
    row?.order_payload && typeof row.order_payload === 'object' ? row.order_payload : {};
  const items = Array.isArray(payload.items)
    ? payload.items
    : Array.isArray(payload.lineItems)
      ? payload.lineItems
      : [];
  return {
    id: String(row?.id || payload.id || ''),
    orderNumber: String(payload.orderNumber || ''),
    customerPhone: String(row?.phone || payload.customerPhone || ''),
    customerName: String(payload.customerNameAr || payload.customerNameEn || ''),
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
    })),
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
    category: String(row.category || row.sub_category || ''),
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

router.get('/ops/snapshot', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const [orders, products, inbox] = await Promise.all([
      getMerchantIncomingOrders(phone),
      getMerchantProducts(phone),
      getChatInbox(phone),
    ]);
    const mapped = orders.map(readOrderMeta);
    const lowStock = (products || []).filter((p) => Number(p.stock_quantity ?? 0) <= 5).length;
    const unreadChats = (inbox || []).reduce((sum, t) => sum + Number(t.unread_count || 0), 0);
    const today = new Date().toISOString().slice(0, 10);
    const todaySalesTotal = mapped
      .filter((o) => String(o.createdAt).startsWith(today) && o.statusKey === 'completed')
      .reduce((sum, o) => sum + Number(o.total || 0), 0);

    return res.json({
      pendingOrders: mapped.filter((o) => o.statusKey === 'pending').length,
      preparingOrders: mapped.filter((o) =>
        ['accepted', 'preparing'].includes(o.statusKey),
      ).length,
      awaitingCourier: mapped.filter(
        (o) => o.statusKey === 'delivering' && o.deliveryStatusKey === 'waiting',
      ).length,
      unreadChats,
      lowStockCount: lowStock,
      todaySalesTotal,
    });
  } catch (error) {
    console.error('kashier ops snapshot error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to load ops snapshot.' });
  }
});

router.get('/orders', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const status = String(req.query.status || '').trim();
    const rows = await getMerchantIncomingOrders(phone);
    let mapped = rows.map(readOrderMeta);
    if (status) mapped = mapped.filter((o) => o.statusKey === status);
    return res.json(mapped.slice(0, 100));
  } catch (error) {
    console.error('kashier orders error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to load orders.' });
  }
});

router.put('/orders/:id/status', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const orderId = String(req.params.id || '').trim();
    const statusKey = String(req.body?.statusKey || '').trim();
    if (!orderId || !statusKey) {
      return res.status(400).json({ message: 'order id and statusKey are required.' });
    }

    const updates = {
      statusKey,
      noteAr: req.body?.note || req.body?.noteAr,
    };

    if (statusKey === 'delivering') {
      updates.deliveryStatusKey = 'waiting';
      updates.deliveryStatusAr = 'بانتظار مندوب';
      updates.deliveryStatusEn = 'Waiting for courier';
    }
    if (statusKey === 'accepted') {
      updates.statusAr = 'مقبول';
      updates.statusEn = 'Accepted';
    }
    if (statusKey === 'rejected') {
      updates.statusAr = 'مرفوض';
      updates.statusEn = 'Rejected';
    }

    const row = await updateIncomingOrderStatus(phone, orderId, updates);
    return res.json(readOrderMeta(row));
  } catch (error) {
    console.error('kashier order status error:', error);
    const status = String(error?.message || '').includes('not allowed') ? 403 : 500;
    return res.status(status).json({ message: error?.message || 'Failed to update order.' });
  }
});

router.get('/products', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const q = String(req.query.q || '').trim().toLowerCase();
    const rows = await getMerchantProducts(phone);
    let mapped = (rows || []).map(mapProductRow);
    // Cashier catalog: no images by design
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
    console.error('kashier products error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to load products.' });
  }
});

router.put('/products', async (req, res) => {
  try {
    const phone = requireOptionalAuthorizedPhone(req, res);
    if (!phone) return;
    const body = req.body || {};
    const nameAr = String(body.nameAr || body.name_ar || '').trim();
    const price = Number(body.price || 0);
    if (!nameAr) {
      return res.status(400).json({ message: 'nameAr is required.' });
    }
    const { saveMerchantProduct } = require('../supabase_repo/merchants');
    const saved = await saveMerchantProduct(phone, {
      id: body.id,
      name_ar: nameAr,
      name_en: String(body.nameEn || body.name_en || nameAr).trim() || nameAr,
      description_ar: String(body.descriptionAr || body.description_ar || nameAr).trim() || nameAr,
      description_en: String(body.descriptionEn || body.description_en || nameAr).trim() || nameAr,
      price,
      barcode: body.barcode,
      stock_quantity: body.stockQuantity ?? body.stock_quantity,
      category: body.category || 'bazar_ghaith',
      sub_category: body.subCategory || body.sub_category || '',
      is_available: body.isAvailable !== false,
      image: '',
      image_base64: null,
    });
    return res.json(mapProductRow(saved));
  } catch (error) {
    console.error('kashier save product error:', error);
    return res.status(500).json({ message: error?.message || 'Failed to save product.' });
  }
});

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

module.exports = router;
