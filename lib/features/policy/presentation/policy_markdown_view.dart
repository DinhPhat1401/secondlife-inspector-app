import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class PolicyTocEntry {
  final String id;
  final String title;
  const PolicyTocEntry(this.id, this.title);
}

enum _MdType { h1, h2, h3, hr, paragraph, ul, ol, table }

class _MdBlock {
  final _MdType type;
  final String id;
  final String text;
  final List<String> items;
  final List<String> headers;
  final List<List<String>> rows;

  const _MdBlock({
    required this.type,
    this.id = '',
    this.text = '',
    this.items = const [],
    this.headers = const [],
    this.rows = const [],
  });
}

class ParsedPolicyMarkdown {
  final List<_MdBlock> _blocks;
  final List<PolicyTocEntry> toc;
  const ParsedPolicyMarkdown._(this._blocks, this.toc);

  static ParsedPolicyMarkdown parse(String markdown) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final blocks = <_MdBlock>[];
    final toc = <PolicyTocEntry>[];
    var headingCount = 0;
    var i = 0;

    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        i++;
        continue;
      }
      if (RegExp(r'^-{3,}$').hasMatch(line) ||
          RegExp(r'^\*{3,}$').hasMatch(line)) {
        blocks.add(const _MdBlock(type: _MdType.hr));
        i++;
        continue;
      }
      final hMatch = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line);
      if (hMatch != null) {
        final level = hMatch.group(1)!.length;
        final text = hMatch.group(2)!.trim();
        headingCount++;
        final id = 'sec_$headingCount';
        final type = level == 1
            ? _MdType.h1
            : level == 2
                ? _MdType.h2
                : _MdType.h3;
        blocks.add(_MdBlock(type: type, id: id, text: text));
        if (type == _MdType.h2) {
          toc.add(PolicyTocEntry(id, text));
        }
        i++;
        continue;
      }
      if (line.contains('|') &&
          i + 1 < lines.length &&
          _isTableSep(lines[i + 1])) {
        final headers = _splitTableRow(line);
        i += 2;
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().contains('|')) {
          rows.add(_splitTableRow(lines[i]));
          i++;
        }
        blocks.add(_MdBlock(type: _MdType.table, headers: headers, rows: rows));
        continue;
      }
      if (RegExp(r'^[-*•]\s+').hasMatch(line)) {
        final items = <String>[];
        while (i < lines.length &&
            RegExp(r'^\s*[-*•]\s+').hasMatch(lines[i])) {
          items.add(lines[i].trim().replaceFirst(RegExp(r'^[-*•]\s+'), ''));
          i++;
        }
        blocks.add(_MdBlock(type: _MdType.ul, items: items));
        continue;
      }
      if (RegExp(r'^\d+\.\s+').hasMatch(line)) {
        final items = <String>[];
        while (i < lines.length &&
            RegExp(r'^\s*\d+\.\s+').hasMatch(lines[i])) {
          items.add(lines[i].trim().replaceFirst(RegExp(r'^\d+\.\s+'), ''));
          i++;
        }
        blocks.add(_MdBlock(type: _MdType.ol, items: items));
        continue;
      }
      final para = <String>[line];
      i++;
      while (i < lines.length) {
        final next = lines[i].trim();
        if (next.isEmpty ||
            RegExp(r'^#{1,3}\s+').hasMatch(next) ||
            RegExp(r'^-{3,}$').hasMatch(next) ||
            RegExp(r'^[-*•]\s+').hasMatch(next) ||
            RegExp(r'^\d+\.\s+').hasMatch(next) ||
            (next.contains('|') &&
                i + 1 < lines.length &&
                _isTableSep(lines[i + 1]))) {
          break;
        }
        para.add(next);
        i++;
      }
      blocks.add(_MdBlock(type: _MdType.paragraph, text: para.join(' ')));
    }

    return ParsedPolicyMarkdown._(blocks, toc);
  }
}

List<String> _splitTableRow(String line) {
  var trimmed = line.trim();
  if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
  if (trimmed.endsWith('|')) trimmed = trimmed.substring(0, trimmed.length - 1);
  return trimmed.split('|').map((c) => c.trim()).toList();
}

bool _isTableSep(String line) {
  final t = line.trim();
  if (!t.contains('|')) return false;
  final cells = _splitTableRow(t);
  return cells.isNotEmpty &&
      cells.every((c) => RegExp(r'^:?-{3,}:?$').hasMatch(c));
}

class PolicyMarkdownView extends StatelessWidget {
  final ParsedPolicyMarkdown parsed;
  final Map<String, GlobalKey>? sectionKeys;
  final Color borderColor;
  final bool isDark;

  const PolicyMarkdownView({
    super.key,
    required this.parsed,
    this.sectionKeys,
    required this.borderColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: parsed._blocks
          .map((block) => _buildBlock(context, block))
          .toList(),
    );
  }

  Widget _buildBlock(BuildContext context, _MdBlock block) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyMedium?.color ?? AppColors.slate900;

    switch (block.type) {
      case _MdType.h1:
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            block.text,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      case _MdType.h2:
        return Container(
          key: sectionKeys?[block.id],
          margin: const EdgeInsets.only(top: 16, bottom: 8),
          padding: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.3),
              ),
            ),
          ),
          child: Text(
            block.text,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : AppColors.slate900,
            ),
          ),
        );
      case _MdType.h3:
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            block.text,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      case _MdType.hr:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1, color: borderColor),
        );
      case _MdType.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _InlineFormattedText(text: block.text, baseColor: textColor),
        );
      case _MdType.ul:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: block.items
                .map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '•  ',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Expanded(
                          child: _InlineFormattedText(
                            text: item,
                            baseColor: textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        );
      case _MdType.ol:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < block.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${i + 1}.',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _InlineFormattedText(
                          text: block.items[i],
                          baseColor: textColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case _MdType.table:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder.all(color: borderColor, width: 1),
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.primary.withValues(alpha: 0.28)
                          : const Color(0xFF24263E),
                    ),
                    children: block.headers
                        .map(
                          (h) => Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Text(
                              h,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  for (var r = 0; r < block.rows.length; r++)
                    TableRow(
                      decoration: BoxDecoration(
                        color: r.isOdd
                            ? (isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : const Color(0xFFFAF8F5))
                            : Colors.transparent,
                      ),
                      children: [
                        for (var c = 0; c < block.headers.length; c++)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: _InlineFormattedText(
                              text: c < block.rows[r].length
                                  ? block.rows[r][c]
                                  : '',
                              baseColor: textColor,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
    }
  }
}

class _InlineFormattedText extends StatelessWidget {
  final String text;
  final Color baseColor;
  final double fontSize;

  const _InlineFormattedText({
    required this.text,
    required this.baseColor,
    this.fontSize = 13.5,
  });

  @override
  Widget build(BuildContext context) {
    final regex = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)');
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in regex.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              fontSize: fontSize - 0.5,
            ),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return Text.rich(
      TextSpan(
        style: TextStyle(fontSize: fontSize, height: 1.5, color: baseColor),
        children: spans,
      ),
    );
  }
}
