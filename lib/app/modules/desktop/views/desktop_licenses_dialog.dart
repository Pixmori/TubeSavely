import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/app_about_dialog.dart';
import '../widgets/desktop_dialog_wrapper.dart';

/// 桌面端开源许可弹窗（左右分栏：左侧包名检索，右侧可复制许可正文）
class DesktopLicensesDialog extends StatefulWidget {
  const DesktopLicensesDialog({super.key, this.version});

  final String? version;

  static Future<void> show(BuildContext context, {String? version}) {
    AppAboutDialog.ensureCustomLicensesRegistered();
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => DesktopDialogWrapper(
        width: 780,
        child: DesktopLicensesDialog(version: version),
      ),
    );
  }

  @override
  State<DesktopLicensesDialog> createState() => _DesktopLicensesDialogState();
}

class _DesktopLicensesDialogState extends State<DesktopLicensesDialog> {
  final TextEditingController _searchController = TextEditingController();
  List<_PackageLicenseGroup> _allPackages = const [];
  List<_PackageLicenseGroup> _filteredPackages = const [];
  String? _selectedPackage;
  String _version = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _version = widget.version?.trim() ?? '';
    _loadData();
    _searchController.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _searchController.removeListener(_applyFilter);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    AppAboutDialog.ensureCustomLicensesRegistered();
    final packageFuture = _version.isEmpty
        ? PackageInfo.fromPlatform().then<PackageInfo?>((v) => v).catchError((_) => null)
        : Future<PackageInfo?>.value(null);

    final grouped = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final pkg in entry.packages) {
        grouped.putIfAbsent(pkg, () => []).add(entry);
      }
    }

    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final packages = sortedKeys
        .map((k) => _PackageLicenseGroup(name: k, entries: grouped[k]!))
        .toList();

    final info = await packageFuture;
    if (!mounted) return;
    setState(() {
      if (_version.isEmpty) {
        _version = info?.version.trim() ?? '';
      }
      _allPackages = packages;
      _filteredPackages = packages;
      _selectedPackage = packages.isNotEmpty ? packages.first.name : null;
      _loading = false;
    });
  }

  void _applyFilter() {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _allPackages
        : _allPackages
            .where((p) => p.name.toLowerCase().contains(query))
            .toList();
    setState(() {
      _filteredPackages = filtered;
      if (filtered.isEmpty) {
        _selectedPackage = null;
      } else if (!filtered.any((p) => p.name == _selectedPackage)) {
        _selectedPackage = filtered.first.name;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final versionSuffix = _version.isEmpty ? '' : ' v$_version';
    final selected = _filteredPackages
        .where((p) => p.name == _selectedPackage)
        .firstOrNull;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部标题与搜索框
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset(
                'assets/images/ic_logo.png',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.tr('about_licenses'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'TubeSavely$versionSuffix · ${AppStrings.tr('licenses_packages_count', params: {'count': '${_allPackages.length}'})}',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 220,
              height: 34,
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 12),
                decoration: InputDecoration(
                  hintText: AppStrings.tr('licenses_search_hint'),
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 14),
                          onPressed: _searchController.clear,
                        ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.onSurface.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // 主体：左包名列表 + 右许可内容
        Container(
          height: 440,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
            ),
            color: theme.colorScheme.onSurface.withValues(alpha: 0.02),
          ),
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : Row(
                  children: [
                    // 左侧包列表
                    SizedBox(
                      width: 230,
                      child: _filteredPackages.isEmpty
                          ? Center(
                              child: Text(
                                AppStrings.tr('no_data'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(6),
                              itemCount: _filteredPackages.length,
                              itemBuilder: (context, index) {
                                final item = _filteredPackages[index];
                                final isSelected =
                                    item.name == _selectedPackage;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: InkWell(
                                    onTap: () {
                                      setState(() {
                                        _selectedPackage = item.name;
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        color: isSelected
                                            ? AppColors.primary
                                                .withValues(alpha: 0.12)
                                            : Colors.transparent,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: isSelected
                                                    ? AppColors.primary
                                                    : theme
                                                        .colorScheme.onSurface,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${item.entries.length}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isSelected
                                                  ? AppColors.primary
                                                  : theme.colorScheme.onSurface
                                                      .withValues(alpha: 0.45),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    ),
                    // 右侧许可详情
                    Expanded(
                      child: selected == null
                          ? const SizedBox.shrink()
                          : SingleChildScrollView(
                              key: ValueKey(selected.name),
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          selected.name,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.06),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          AppStrings.tr(
                                            'licenses_entry_count',
                                            params: {
                                              'count':
                                                  '${selected.entries.length}',
                                            },
                                          ),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.65),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  for (var i = 0;
                                      i < selected.entries.length;
                                      i++) ...[
                                    if (i > 0)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.08),
                                        ),
                                      ),
                                    SelectableText(
                                      selected.entries[i].paragraphs
                                          .map((p) => p.text)
                                          .join('\n\n'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.55,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.8),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PackageLicenseGroup {
  const _PackageLicenseGroup({
    required this.name,
    required this.entries,
  });

  final String name;
  final List<LicenseEntry> entries;
}
