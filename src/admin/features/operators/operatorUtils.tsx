import type {
  CourierSummary,
  DriverSummary,
  OperatorDocumentKey,
  OperatorDocuments,
} from '../../../admin-types';
import { AdminAvatar } from '../../components/AdminAvatar';

export type OperatorKind = 'driver' | 'courier';

export interface OperatorDocumentDef {
  key: OperatorDocumentKey;
  label: string;
}

/** المستندات المطلوبة لكل نوع مشغل — ترتيب العرض في اللوحة ونموذج التسجيل. */
export function operatorDocumentDefs(kind: OperatorKind): OperatorDocumentDef[] {
  const vehicleLabel = kind === 'driver' ? 'صورة السيارة' : 'صورة الدراجة';
  const regLabel = kind === 'driver' ? 'سنوية السيارة' : 'سنوية المركبة';
  return [
    { key: 'profileImage', label: 'صورة شخصية' },
    { key: kind === 'driver' ? 'carImage' : 'vehicleImage', label: vehicleLabel },
    { key: 'idFrontImage', label: 'هوية (الوجه)' },
    { key: 'idBackImage', label: 'هوية (الظهر)' },
    { key: 'residenceCardImage', label: 'بطاقة السكن' },
    { key: 'vehicleRegFrontImage', label: `${regLabel} (الوجه)` },
    { key: 'vehicleRegBackImage', label: `${regLabel} (الظهر)` },
  ];
}
export type OperatorFilter = 'all' | 'pending' | 'approved' | 'rejected' | 'suspended';

export function operatorAvatarUrl(row: DriverSummary | CourierSummary) {
  const docs = row.documents;
  return (
    docs?.profileImage ||
    docs?.vehicleImage ||
    docs?.carImage ||
    ('vehicleImage' in row ? row.vehicleImage : '') ||
    ('carImage' in row ? row.carImage : '') ||
    ''
  ).trim();
}

export function taxiTypeLabel(value?: string | null) {
  switch (String(value || '').trim()) {
    case 'tuktuk':
      return 'تكتك';
    case 'wazz':
      return 'واز';
    case 'starx11':
      return 'ستاركس 11 راكب';
    case 'economic':
      return 'تكسي اقتصادي';
    default:
      return value || '—';
  }
}

export function ApprovalStatusBadge({
  row,
}: {
  row: { isApproved: boolean; approvalStatus: string; isSuspended: boolean };
}) {
  if (row.isSuspended) {
    return <span className="adm-badge adm-badge-danger">موقوف</span>;
  }
  if (row.isApproved || row.approvalStatus === 'approved') {
    return <span className="adm-badge adm-badge-success">معتمد</span>;
  }
  if (row.approvalStatus === 'rejected') {
    return <span className="adm-badge adm-badge-danger">مرفوض</span>;
  }
  return <span className="adm-badge adm-badge-warning">معلق</span>;
}

export function OperatorAvatar({ row }: { row: DriverSummary | CourierSummary }) {
  return <AdminAvatar src={operatorAvatarUrl(row)} alt={row.name || row.phone} />;
}

export function operatorDocumentItems(
  kind: OperatorKind,
  row: DriverSummary | CourierSummary,
): Array<{ key: OperatorDocumentKey; label: string; url?: string }> {
  const docs: OperatorDocuments = {
    ...(row.documents || {}),
  };
  if (kind === 'driver') {
    const driver = row as DriverSummary;
    if (!docs.carImage && driver.carImage) docs.carImage = driver.carImage;
    if (!docs.vehicleImage && driver.carImage) docs.vehicleImage = driver.carImage;
  } else {
    const courier = row as CourierSummary;
    if (!docs.vehicleImage && courier.vehicleImage) docs.vehicleImage = courier.vehicleImage;
  }

  return operatorDocumentDefs(kind).map((def) => ({
    key: def.key,
    label: def.label,
    url:
      def.key === 'carImage'
        ? docs.carImage || docs.vehicleImage
        : docs[def.key],
  }));
}

export function matchesOperatorFilter(
  row: { approvalStatus: string; isApproved: boolean; isSuspended: boolean },
  filter: OperatorFilter,
) {
  if (filter === 'all') return true;
  if (filter === 'suspended') return row.isSuspended;
  if (filter === 'approved') return row.isApproved || row.approvalStatus === 'approved';
  if (filter === 'rejected') return row.approvalStatus === 'rejected';
  return row.approvalStatus === 'pending' || (!row.isApproved && row.approvalStatus !== 'rejected');
}
