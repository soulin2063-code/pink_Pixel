import 'package:flutter/material.dart';

import '../core/responsive.dart';
import '../core/strings_fr.dart';
import 'empty_view.dart';

class ResponsiveColumn<T> {
  const ResponsiveColumn({
    required this.label,
    required this.cellBuilder,
  });

  final String label;
  final Widget Function(BuildContext context, T item) cellBuilder;
}

class ResponsiveTable<T> extends StatelessWidget {
  const ResponsiveTable({
    super.key,
    required this.items,
    required this.columns,
    required this.cardBuilder,
    this.onTap,
    this.emptyMessage,
    this.shrinkWrap = false,
  });

  final List<T> items;
  final List<ResponsiveColumn<T>> columns;
  final Widget Function(BuildContext context, T item) cardBuilder;
  final void Function(T item)? onTap;
  final String? emptyMessage;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return EmptyView(message: emptyMessage ?? StringsFr.noRecords);
    }

    return ResponsiveBuilder(
      builder: (context, size, width) {
        if (size == LayoutSize.compact) {
          return ListView.separated(
            key: const ValueKey('responsive_table_cards'),
            shrinkWrap: shrinkWrap,
            physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap != null ? () => onTap!(item) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(14),
                      child: cardBuilder(context, item),
                    ),
                  ),
                ),
              );
            },
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final table = DataTable(
              key: const ValueKey('responsive_table_datatable'),
              showCheckboxColumn: false,
              dataRowMinHeight: 56,
              dataRowMaxHeight: double.infinity,
              columnSpacing: 20,
              columns: columns
                  .map(
                    (col) => DataColumn(
                      label: Text(
                        col.label,
                        textAlign: TextAlign.start,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                  .toList(growable: false),
              rows: items
                  .map(
                    (item) => DataRow(
                      onSelectChanged:
                          onTap != null ? (_) => onTap!(item) : null,
                      cells: columns
                          .map((col) => DataCell(col.cellBuilder(context, item)))
                          .toList(growable: false),
                    ),
                  )
                  .toList(growable: false),
            );

            return Card(
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: shrinkWrap
                      ? table
                      : SingleChildScrollView(child: table),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
