import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const DailyDiaryApp());
}

class DailyDiaryApp extends StatelessWidget {
  const DailyDiaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '每日小记',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const DiaryHomePage(),
    );
  }
}

class DiaryVersion {
  final String id;
  final String timestamp;
  final String message;
  final String content;

  const DiaryVersion({
    required this.id,
    required this.timestamp,
    required this.message,
    required this.content,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp,
      'message': message,
      'content': content,
    };
  }

  factory DiaryVersion.fromJson(Map<String, dynamic> json) {
    return DiaryVersion(
      id: json['id']?.toString() ?? '',
      timestamp: json['timestamp']?.toString() ?? '',
      message: json['message']?.toString() ?? '编辑日记',
      content: json['content']?.toString() ?? '',
    );
  }
}

class DiaryEntry {
  final String date;
  final String currentContent;
  final List<DiaryVersion> versions;

  const DiaryEntry({
    required this.date,
    required this.currentContent,
    required this.versions,
  });

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'currentContent': currentContent,
      'versions': versions.map((version) => version.toJson()).toList(),
    };
  }

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['versions'];

    final versions = rawVersions is List
        ? rawVersions
            .whereType<Map>()
            .map(
              (value) => DiaryVersion.fromJson(
                Map<String, dynamic>.from(value),
              ),
            )
            .toList()
        : <DiaryVersion>[];

    return DiaryEntry(
      date: json['date']?.toString() ?? '',
      currentContent:
          json['currentContent']?.toString() ?? json['content']?.toString() ?? '',
      versions: versions,
    );
  }
}

class DiffLine {
  final String type;
  final String text;

  const DiffLine({
    required this.type,
    required this.text,
  });
}

class DiaryHomePage extends StatefulWidget {
  const DiaryHomePage({super.key});

  @override
  State<DiaryHomePage> createState() => _DiaryHomePageState();
}

class _DiaryHomePageState extends State<DiaryHomePage> {
  static const String _storageKey = 'diary_entries_v2';

  final TextEditingController _controller = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  Map<String, DiaryEntry> _entries = {};

  String get _selectedDateKey {
    final y = _selectedDate.year.toString().padLeft(4, '0');
    final m = _selectedDate.month.toString().padLeft(2, '0');
    final d = _selectedDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DiaryEntry? get _currentEntry => _entries[_selectedDateKey];

  bool get _hasCurrentDiary {
    return _currentEntry?.currentContent.trim().isNotEmpty ?? false;
  }

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final rawData = prefs.getString(_storageKey);

    if (!mounted) return;

    if (rawData == null || rawData.isEmpty) {
      setState(() {
        _entries = {};
        _controller.text = '';
      });
      return;
    }

    try {
      final decoded = jsonDecode(rawData);

      if (decoded is! Map) {
        setState(() {
          _entries = {};
          _controller.text = '';
        });
        return;
      }

      final loadedEntries = <String, DiaryEntry>{};

      for (final item in decoded.entries) {
        if (item.value is Map) {
          loadedEntries[item.key.toString()] = DiaryEntry.fromJson(
            Map<String, dynamic>.from(item.value as Map),
          );
        }
      }

      setState(() {
        _entries = loadedEntries;
        _controller.text = _entries[_selectedDateKey]?.currentContent ?? '';
      });
    } catch (_) {
      setState(() {
        _entries = {};
        _controller.text = '';
      });
    }
  }

  Future<void> _saveEntries() async {
    final prefs = await SharedPreferences.getInstance();

    final encoded = jsonEncode(
      _entries.map((key, entry) => MapEntry(key, entry.toJson())),
    );

    await prefs.setString(_storageKey, encoded);
  }

  String _makeVersionId(String content) {
    final seed =
        '${DateTime.now().microsecondsSinceEpoch}|$_selectedDateKey|$content';

    int hash = 0x811c9dc5;

    for (final codeUnit in seed.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }

    return hash.toRadixString(16).padLeft(8, '0').substring(0, 7);
  }

  DiaryVersion _createVersion({
    required String message,
    required String content,
  }) {
    return DiaryVersion(
      id: _makeVersionId(content),
      timestamp: DateTime.now().toIso8601String(),
      message: message,
      content: content,
    );
  }

  Future<void> _saveCurrentDiary() async {
    final content = _controller.text;

    if (content.trim().isEmpty) {
      _showMessage('日记内容不能为空');
      return;
    }

    final oldEntry = _entries[_selectedDateKey];

    if (oldEntry != null && oldEntry.currentContent == content) {
      _showMessage('内容没有变化，不需要提交新版本');
      return;
    }

    final version = _createVersion(
      message: oldEntry == null ? '创建日记' : '编辑日记',
      content: content,
    );

    final updatedEntry = DiaryEntry(
      date: _selectedDateKey,
      currentContent: content,
      versions: [
        ...?oldEntry?.versions,
        version,
      ],
    );

    setState(() {
      _entries[_selectedDateKey] = updatedEntry;
    });

    await _saveEntries();

    if (!mounted) return;
    _showMessage('已提交版本 ${version.id}');
  }

  Future<void> _deleteCurrentDiary() async {
    final oldEntry = _entries[_selectedDateKey];

    if (oldEntry == null || oldEntry.versions.isEmpty) {
      _showMessage('这一天还没有日记');
      return;
    }

    if (oldEntry.currentContent.trim().isEmpty) {
      _showMessage('当前内容已经为空');
      return;
    }

    final version = _createVersion(
      message: '删除当前内容',
      content: '',
    );

    final updatedEntry = DiaryEntry(
      date: _selectedDateKey,
      currentContent: '',
      versions: [
        ...oldEntry.versions,
        version,
      ],
    );

    setState(() {
      _entries[_selectedDateKey] = updatedEntry;
      _controller.clear();
    });

    await _saveEntries();

    if (!mounted) return;
    _showMessage('已生成删除版本 ${version.id}');
  }

  Future<void> _restoreVersion(DiaryVersion version) async {
    final oldEntry = _entries[_selectedDateKey];

    if (oldEntry == null) {
      _showMessage('找不到当前日期的日记');
      return;
    }

    if (oldEntry.currentContent == version.content) {
      _showMessage('当前内容已经是这个版本');
      return;
    }

    final restoreVersion = _createVersion(
      message: '恢复到 ${version.id}',
      content: version.content,
    );

    final updatedEntry = DiaryEntry(
      date: _selectedDateKey,
      currentContent: version.content,
      versions: [
        ...oldEntry.versions,
        restoreVersion,
      ],
    );

    setState(() {
      _entries[_selectedDateKey] = updatedEntry;
      _controller.text = version.content;
    });

    await _saveEntries();

    if (!mounted) return;
    _showMessage('已恢复，并提交新版本 ${restoreVersion.id}');
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('zh', 'CN'),
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '选择日期',
      cancelText: '取消',
      confirmText: '确定',
      fieldLabelText: '输入日期',
      fieldHintText: '年/月/日',
      errorFormatText: '请输入有效日期',
      errorInvalidText: '日期超出可选范围',
    );

    if (picked == null) return;

    setState(() {
      _selectedDate = picked;
      _controller.text = _entries[_selectedDateKey]?.currentContent ?? '';
    });
  }

  void _openHistoryPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DiaryHistoryPage(
          entries: _entries,
          onSelect: (dateKey) {
            final parts = dateKey.split('-');
            final date = DateTime(
              int.parse(parts[0]),
              int.parse(parts[1]),
              int.parse(parts[2]),
            );

            setState(() {
              _selectedDate = date;
              _controller.text = _entries[dateKey]?.currentContent ?? '';
            });
          },
        ),
      ),
    );
  }

  void _openVersionsPage() {
    final entry = _entries[_selectedDateKey];

    if (entry == null || entry.versions.isEmpty) {
      _showMessage('这一天还没有版本记录');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VersionHistoryPage(
          dateKey: _selectedDateKey,
          entry: entry,
          onRestore: _restoreVersion,
        ),
      ),
    );
  }

  void _showMessage(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final versionCount = _currentEntry?.versions.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('每日小记'),
        actions: [
          IconButton(
            onPressed: _openHistoryPage,
            icon: const Icon(Icons.history),
            tooltip: '历史日记',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_month),
                title: Text('日期：$_selectedDateKey'),
                subtitle: Text(
                  _hasCurrentDiary
                      ? '当前有日记，已有 $versionCount 个版本'
                      : versionCount > 0
                          ? '当前内容为空，但保留 $versionCount 个历史版本'
                          : '这一天还没有日记',
                ),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: _pickDate,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: '今天发生了什么？写下来吧...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  filled: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saveCurrentDiary,
                    icon: const Icon(Icons.save),
                    label: const Text('提交版本'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: _openVersionsPage,
                  icon: const Icon(Icons.account_tree),
                  label: const Text('版本'),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: _deleteCurrentDiary,
                  icon: const Icon(Icons.delete),
                  tooltip: '删除当前内容',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class DiaryHistoryPage extends StatelessWidget {
  final Map<String, DiaryEntry> entries;
  final void Function(String dateKey) onSelect;

  const DiaryHistoryPage({
    super.key,
    required this.entries,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final sortedKeys = entries.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: const Text('历史日记'),
      ),
      body: sortedKeys.isEmpty
          ? const Center(
              child: Text('还没有保存过日记'),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: sortedKeys.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final dateKey = sortedKeys[index];
                final entry = entries[dateKey]!;
                final preview = _previewContent(entry.currentContent);

                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.book),
                    title: Text(dateKey),
                    subtitle: Text(preview),
                    trailing: Text('${entry.versions.length} 版'),
                    onTap: () {
                      onSelect(dateKey);
                      Navigator.pop(context);
                    },
                  ),
                );
              },
            ),
    );
  }
}

class VersionHistoryPage extends StatelessWidget {
  final String dateKey;
  final DiaryEntry entry;
  final Future<void> Function(DiaryVersion version) onRestore;

  const VersionHistoryPage({
    super.key,
    required this.dateKey,
    required this.entry,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final versions = entry.versions;

    return Scaffold(
      appBar: AppBar(
        title: Text('$dateKey 的版本'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: versions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final originalIndex = versions.length - 1 - index;
          final version = versions[originalIndex];
          final previousContent =
              originalIndex > 0 ? versions[originalIndex - 1].content : '';

          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Text('${originalIndex + 1}'),
              ),
              title: Text('${version.message} · ${version.id}'),
              subtitle: Text(
                '${_formatDateTime(version.timestamp)}\n'
                '${_previewContent(version.content)}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VersionDetailPage(
                      dateKey: dateKey,
                      version: version,
                      previousContent: previousContent,
                      onRestore: onRestore,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class VersionDetailPage extends StatelessWidget {
  final String dateKey;
  final DiaryVersion version;
  final String previousContent;
  final Future<void> Function(DiaryVersion version) onRestore;

  const VersionDetailPage({
    super.key,
    required this.dateKey,
    required this.version,
    required this.previousContent,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final diffLines = _buildDiffLines(previousContent, version.content);

    return Scaffold(
      appBar: AppBar(
        title: Text('版本 ${version.id}'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.save),
                title: Text(version.message),
                subtitle: Text(
                  '日期：$dateKey\n'
                  '版本：${version.id}\n'
                  '时间：${_formatDateTime(version.timestamp)}',
                ),
                isThreeLine: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      await onRestore(version);
                      navigator.popUntil((route) => route.isFirst);
                    },
                    icon: const Icon(Icons.restore),
                    label: const Text('恢复此版本'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '与上一个版本的差异',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: ListView.builder(
                  itemCount: diffLines.length,
                  itemBuilder: (context, index) {
                    final line = diffLines[index];

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${line.type} ${line.text}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: line.type == ' '
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

List<DiffLine> _buildDiffLines(String oldText, String newText) {
  final oldLines = const LineSplitter().convert(oldText);
  final newLines = const LineSplitter().convert(newText);

  if (oldLines.isEmpty && newLines.isEmpty) {
    return const [DiffLine(type: ' ', text: '空内容')];
  }

  final dp = List.generate(
    oldLines.length + 1,
    (_) => List<int>.filled(newLines.length + 1, 0),
  );

  for (int i = oldLines.length - 1; i >= 0; i--) {
    for (int j = newLines.length - 1; j >= 0; j--) {
      if (oldLines[i] == newLines[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        dp[i][j] = dp[i + 1][j] >= dp[i][j + 1]
            ? dp[i + 1][j]
            : dp[i][j + 1];
      }
    }
  }

  final result = <DiffLine>[];
  int i = 0;
  int j = 0;

  while (i < oldLines.length && j < newLines.length) {
    if (oldLines[i] == newLines[j]) {
      result.add(DiffLine(type: ' ', text: oldLines[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      result.add(DiffLine(type: '-', text: oldLines[i]));
      i++;
    } else {
      result.add(DiffLine(type: '+', text: newLines[j]));
      j++;
    }
  }

  while (i < oldLines.length) {
    result.add(DiffLine(type: '-', text: oldLines[i]));
    i++;
  }

  while (j < newLines.length) {
    result.add(DiffLine(type: '+', text: newLines[j]));
    j++;
  }

  if (result.isEmpty) {
    return const [DiffLine(type: ' ', text: '没有差异')];
  }

  return result;
}

String _formatDateTime(String isoString) {
  final parsed = DateTime.tryParse(isoString);

  if (parsed == null) {
    return isoString;
  }

  final local = parsed.toLocal();

  String two(int value) {
    return value.toString().padLeft(2, '0');
  }

  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

String _previewContent(String content) {
  final normalized = content.trim().replaceAll('\n', ' ');

  if (normalized.isEmpty) {
    return '当前内容为空，可从历史版本恢复';
  }

  if (normalized.length > 40) {
    return '${normalized.substring(0, 40)}...';
  }

  return normalized;
}
