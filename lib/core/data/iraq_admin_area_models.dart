class IraqLocality {
  final String id;
  final String nameAr;
  final bool selectable;

  const IraqLocality({
    required this.id,
    required this.nameAr,
    this.selectable = true,
  });
}

class IraqDistrict {
  final String id;
  final String nameAr;
  final bool selectable;
  final List<IraqLocality> localities;

  const IraqDistrict({
    required this.id,
    required this.nameAr,
    required this.localities,
    this.selectable = true,
  });
}

class IraqGovernorateOption {
  final String id;
  final String nameAr;
  final List<IraqDistrict> districts;

  const IraqGovernorateOption({
    required this.id,
    required this.nameAr,
    required this.districts,
  });
}
