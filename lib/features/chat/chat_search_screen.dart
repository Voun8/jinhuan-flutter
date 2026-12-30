import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/jinhuan_api_client.dart';
import '../../core/widgets/jinhuan_loading.dart';
import '../../data/models/chat_model.dart';
import 'chat_formatters.dart';

/// Server-side history search. Results never replace the live room timeline.
class ChatSearchScreen extends ConsumerStatefulWidget {
  const ChatSearchScreen({
    super.key,
    required this.groupId,
    this.initialQuery = '',
  });

  final int groupId;
  final String initialQuery;

  @override
  ConsumerState<ChatSearchScreen> createState() => _ChatSearchScreenState();
}

class _ChatSearchScreenState extends ConsumerState<ChatSearchScreen> {
  late final _input = TextEditingController(text: widget.initialQuery);
  Timer? _debounce;
  int _generation = 0;
  bool _imagesOnly = false;
  bool _loading = false;
  bool _more = false;
  bool _searched = false;
  String? _error;
  List<ChatMessage> _items = const [];
  static final _sender = RegExp(r'(?:^|\s)@(\S+)');

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.isNotEmpty) {
      Future<void>.microtask(() {
        if (mounted) unawaited(_search());
      });
    }
  }

  @override
  void dispose() {
    ++_generation;
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  bool get _hasFilter => _input.text.trim().isNotEmpty || _imagesOnly;

  void _changed() {
    _debounce?.cancel();
    // Invalidate immediately, including while the replacement query debounces.
    ++_generation;
    setState(() {
      _items = const [];
      _more = false;
      _searched = false;
      _loading = false;
      _error = null;
    });
    if (_hasFilter) {
      _debounce = Timer(const Duration(milliseconds: 300), _search);
    }
  }

  Future<void> _search({bool loadMore = false}) async {
    _debounce?.cancel();
    if (loadMore && (_loading || !_more || _items.isEmpty)) return;
    final generation = ++_generation;
    final raw = _input.text.trim();
    final sender = _sender.firstMatch(raw);
    final who = sender?[1] ?? '';
    final query = raw.replaceFirst(_sender, '').trim();
    if (query.isEmpty && who.isEmpty && !_imagesOnly) {
      setState(() {
        _items = const [];
        _loading = _more = _searched = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      if (!loadMore) {
        _items = const [];
        _more = false;
      }
    });
    try {
      final page = await ref
          .read(jinhuanApiClientProvider)
          .searchGroupMessages(
            widget.groupId,
            query: query,
            username: who,
            imagesOnly: _imagesOnly,
            before: loadMore ? _items.last.id : null,
          );
      if (!mounted || generation != _generation) return;
      final ids = _items.map((m) => m.id).toSet();
      final fresh = page.items.where((m) => ids.add(m.id)).toList();
      setState(() {
        _items = loadMore ? [..._items, ...fresh] : fresh;
        _more = page.more && fresh.isNotEmpty;
        _loading = false;
        _searched = true;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error is JinhuanApiException ? error.message : '搜索失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('搜索聊天记录')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _input,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => _changed(),
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  labelText: '内容、#话题 或 @用户名',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: '清空搜索',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _input.clear();
                      _changed();
                    },
                  ),
                ),
              ),
            ),
            CheckboxListTile(
              dense: true,
              title: const Text('只看图片'),
              subtitle: const Text('只能搜索你本次入群后的消息'),
              value: _imagesOnly,
              onChanged: (value) {
                _imagesOnly = value ?? false;
                _changed();
                unawaited(_search());
              },
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(child: Text(_error!)),
                    TextButton(
                      onPressed: () => _search(loadMore: _items.isNotEmpty),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _items.isEmpty
                  ? Center(
                      child: _loading
                          ? const JinhuanLoading()
                          : Text(_searched ? '没有找到相关消息' : '输入关键词、#话题 或 @用户名搜索'),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: _items.length + (_more ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _items.length) {
                          return Center(
                            child: _loading
                                ? const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: JinhuanLoading(),
                                  )
                                : TextButton(
                                    onPressed: () => _search(loadMore: true),
                                    child: const Text('更多结果'),
                                  ),
                          );
                        }
                        final message = _items[index];
                        final text = ChatFormatters.stripQuotes(message.body);
                        final time = message.createdAt.toLocal();
                        return ListTile(
                          key: ValueKey('chat-search-${message.id}'),
                          title: Text(message.sender.displayName),
                          subtitle: Text(
                            text.trim().isEmpty ? '[图片]' : text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            '${time.month}/${time.day} '
                            '${time.hour.toString().padLeft(2, '0')}:'
                            '${time.minute.toString().padLeft(2, '0')}',
                          ),
                          onTap: () => Navigator.of(context).pop(message.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
