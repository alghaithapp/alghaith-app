import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// حقل بحث حديث لعناوين التكسي مع حدود واضحة.
class TaxiTripSearchField extends StatefulWidget {
  const TaxiTripSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    required this.iconColor,
    this.focusNode,
    this.trailing,
    this.onTap,
    this.onClear,
    this.accentDotColor,
    this.showBottomRadius = true,
    this.showTopRadius = true,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final Color iconColor;
  final FocusNode? focusNode;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final Color? accentDotColor;
  final bool showBottomRadius;
  final bool showTopRadius;

  @override
  State<TaxiTripSearchField> createState() => _TaxiTripSearchFieldState();
}

class _TaxiTripSearchFieldState extends State<TaxiTripSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant TaxiTripSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: Radius.circular(widget.showTopRadius ? 16 : 0),
      topRight: Radius.circular(widget.showTopRadius ? 16 : 0),
      bottomLeft: Radius.circular(widget.showBottomRadius ? 16 : 0),
      bottomRight: Radius.circular(widget.showBottomRadius ? 16 : 0),
    );
    final dotColor = widget.accentDotColor ?? widget.iconColor;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: const Color(0xFFE2E8F0),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: dotColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(widget.icon, color: widget.iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: widget.hint,
                  hintStyle: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade500,
                  ),
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  suffixIcon: widget.controller.text.isNotEmpty
                      ? GestureDetector(
                          onTap: widget.onClear ??
                              () {
                                widget.controller.clear();
                                FocusScope.of(context).unfocus();
                              },
                          child: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// بطاقة عصرية تجمع حقلي الانطلاق والوجهة مع خط زمني بينهما.
class TaxiTripRouteFieldsCard extends StatelessWidget {
  const TaxiTripRouteFieldsCard({
    super.key,
    required this.pickupController,
    required this.dropoffController,
    required this.onPickupTap,
    required this.onDropoffTap,
    required this.onPickupClear,
    required this.onDropoffClear,
    this.dropoffFocusNode,
  });

  final TextEditingController pickupController;
  final TextEditingController dropoffController;
  final VoidCallback onPickupTap;
  final VoidCallback onDropoffTap;
  final VoidCallback onPickupClear;
  final VoidCallback onDropoffClear;
  final FocusNode? dropoffFocusNode;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RouteFieldRow(
            controller: pickupController,
            hint: 'نقطة الانطلاق',
            icon: Icons.radio_button_checked,
            accent: AppColors.primary,
            onTap: onPickupTap,
            onClear: onPickupClear,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Row(
              children: [
                Container(
                  width: 2,
                  height: 14,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.primary.withValues(alpha: 0.7),
                        AppColors.accent.withValues(alpha: 0.7),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 1,
                    color: const Color(0xFFF1F5F9),
                  ),
                ),
              ],
            ),
          ),
          _RouteFieldRow(
            controller: dropoffController,
            hint: 'نقطة الوصول',
            icon: Icons.location_on_rounded,
            accent: AppColors.accent,
            focusNode: dropoffFocusNode,
            onTap: onDropoffTap,
            onClear: onDropoffClear,
          ),
        ],
      ),
    );
  }
}

class _RouteFieldRow extends StatefulWidget {
  const _RouteFieldRow({
    required this.controller,
    required this.hint,
    required this.icon,
    required this.accent,
    required this.onTap,
    required this.onClear,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final FocusNode? focusNode;

  @override
  State<_RouteFieldRow> createState() => _RouteFieldRowState();
}

class _RouteFieldRowState extends State<_RouteFieldRow> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant _RouteFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: widget.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(widget.icon, color: widget.accent, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: widget.hint,
                    hintStyle: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade500,
                    ),
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (widget.controller.text.isNotEmpty)
                GestureDetector(
                  onTap: widget.onClear,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
