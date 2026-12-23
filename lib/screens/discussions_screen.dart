import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class DiscussionsScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const DiscussionsScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<DiscussionsScreen> createState() => _DiscussionsScreenState();
}

class _DiscussionsScreenState extends State<DiscussionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  io.Socket? _socket;
  bool _socketConnected = false;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _channels = [];
  List<Map<String, dynamic>> _contacts = [];
  Set<int> _onlineUsers = {};
  final TextEditingController _searchCtrl = TextEditingController();

  // Active thread state
  Map<String, dynamic>? _activeChannel;
  List<Map<String, dynamic>> _messages = [];
  bool _loadingMessages = false;
  String? _typingUser;
  Timer? _typingTimer;
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
    _connectSocket();
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _socket?.dispose();
    _tabs.dispose();
    _searchCtrl.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _connectSocket() {
    final token = widget.session.token;
    if (token == null || token.isEmpty) return;

    final socket = io.io(
      widget.session.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token})
          .enableAutoConnect()
          .build(),
    );

    socket.onConnect((_) {
      if (!mounted) return;
      setState(() => _socketConnected = true);
      if (_activeChannel != null) {
        socket.emit('join_channel', Formatters.toInt(_activeChannel!['id']));
      }
    });

    socket.onDisconnect((_) {
      if (mounted) setState(() => _socketConnected = false);
    });

    socket.on('online_users', (data) {
      if (!mounted || data is! List) return;
      setState(() {
        _onlineUsers = data.map((e) => Formatters.toInt(e)).toSet();
      });
    });

    socket.on('user_online', (data) {
      if (!mounted || data is! Map) return;
      setState(() => _onlineUsers.add(Formatters.toInt(data['userId'])));
    });

    socket.on('user_offline', (data) {
      if (!mounted || data is! Map) return;
      setState(() => _onlineUsers.remove(Formatters.toInt(data['userId'])));
    });

    socket.on('new_message', (data) {
      if (!mounted || data is! Map) return;
      final incoming = Map<String, dynamic>.from(data);
      final incomingCh = Formatters.toInt(incoming['channelId']);
      if (_activeChannel != null && Formatters.toInt(_activeChannel!['id']) == incomingCh) {
        setState(() {
          final tmpId = incoming['tmpId'];
          if (tmpId != null) {
            _messages.removeWhere((m) => m['tmpId'] == tmpId);
          }
          if (!_messages.any((m) => Formatters.toInt(m['id']) == Formatters.toInt(incoming['id']))) {
            _messages.add(incoming);
          }
        });
        _scrollToBottom();
      }
    });

    socket.on('message_deleted', (data) {
      if (!mounted || data is! Map) return;
      final msgId = Formatters.toInt(data['messageId']);
      setState(() => _messages.removeWhere((m) => Formatters.toInt(m['id']) == msgId));
    });

    socket.on('user_typing', (data) {
      if (!mounted || data is! Map || _activeChannel == null) return;
      if (Formatters.toInt(data['channelId']) == Formatters.toInt(_activeChannel!['id']) &&
          Formatters.toInt(data['userId']) != widget.session.userId) {
        setState(() => _typingUser = (data['userName'] ?? 'Someone').toString());
      }
    });

    socket.on('user_stop_typing', (_) {
      if (mounted) setState(() => _typingUser = null);
    });

    _socket = socket;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        widget.api.get('/api/channels'),
        widget.api.get('/api/users/contacts'),
      ]);
      if (!mounted) return;
      setState(() {
        _channels = ((res[0]['channels'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _contacts = ((res[1]['contacts'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _openChannel(Map<String, dynamic> ch) async {
    final chId = Formatters.toInt(ch['id']);
    final isMember = ch['is_member'] == true || ch['is_member'] == 1;
    if (!isMember && ch['type'] != 'general') {
      try {
        await widget.api.post('/api/channels/$chId');
      } on ApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
        );
        return;
      }
    }

    setState(() {
      _activeChannel = ch;
      _loadingMessages = true;
      _typingUser = null;
    });
    _socket?.emit('join_channel', chId);

    try {
      final res = await widget.api.get('/api/messages', query: {'channelId': chId});
      if (!mounted) return;
      setState(() {
        _messages = ((res['messages'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loadingMessages = false;
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMessages = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  Future<void> _startDm(Map<String, dynamic> contact) async {
    try {
      final res = await widget.api.post(
        '/api/channels',
        body: {
          'name': (contact['name'] ?? 'Direct Message').toString(),
          'type': 'direct',
          'dm_user_id': Formatters.toInt(contact['id']),
        },
      );
      final channel = res['channel'] as Map<String, dynamic>?;
      if (channel != null) {
        await _load();
        await _openChannel(channel);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  Future<void> _openCreateChannelSheet() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String type = 'general';
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create Channel',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Channel Name *',
                  hintText: 'e.g., frontend-team',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(value: 'general', child: Text('Open / General')),
                  DropdownMenuItem(value: 'department', child: Text('Department')),
                  DropdownMenuItem(value: 'project', child: Text('Project')),
                ],
                onChanged: (v) => setSheetState(() => type = v ?? 'general'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (nameCtrl.text.trim().isEmpty) return;
                        setSheetState(() => saving = true);
                        try {
                          await widget.api.post(
                            '/api/channels',
                            body: {
                              'name': nameCtrl.text.trim(),
                              'type': type,
                              'description': descCtrl.text.trim(),
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _load();
                        } on ApiException catch (e) {
                          setSheetState(() => saving = false);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
                            );
                          }
                        }
                      },
                child: Text(saving ? 'Creating...' : 'Create Channel'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _activeChannel == null) return;
    final chId = Formatters.toInt(_activeChannel!['id']);
    _msgCtrl.clear();

    if (_socketConnected && _socket != null) {
      final tmpId = 'tmp-${DateTime.now().millisecondsSinceEpoch}';
      setState(() {
        _messages.add({
          'id': -DateTime.now().millisecondsSinceEpoch,
          'tmpId': tmpId,
          'channelId': chId,
          'userId': widget.session.userId,
          'userName': widget.session.fullName,
          'message': text,
          'createdAt': DateTime.now().toIso8601String(),
        });
      });
      _scrollToBottom();
      _socket!.emit('send_message', {
        'channelId': chId,
        'message': text,
        'tmpId': tmpId,
      });
      _socket!.emit('stop_typing', {'channelId': chId});
      return;
    }

    try {
      final res = await widget.api.post(
        '/api/messages',
        body: {'channelId': chId, 'message': text},
      );
      final msg = res['data'] ?? res['messageData'];
      if (msg is Map<String, dynamic>) {
        setState(() => _messages.add(msg));
      } else {
        await _openChannel(_activeChannel!);
      }
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_activeChannel != null) {
      return _buildChatThread(_activeChannel!);
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final groupChannels = _channels
        .where((c) => c['type'] != 'direct')
        .where((c) => q.isEmpty || (c['name'] ?? '').toString().toLowerCase().contains(q))
        .toList();
    final filteredContacts = _contacts
        .where((c) => q.isEmpty || (c['name'] ?? '').toString().toLowerCase().contains(q))
        .toList();

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navyMid,
        foregroundColor: Colors.white,
        onPressed: _openCreateChannelSheet,
        icon: const Icon(Icons.add_comment_rounded),
        label: const Text('New Channel'),
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.navyDark,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text(
                      'Team Chat',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      _socketConnected ? 'Live' : 'REST Sync',
                      color: Colors.white,
                      background: _socketConnected ? AppColors.emerald : AppColors.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search channels or teammates...',
                    fillColor: Colors.white,
                    filled: true,
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: AppColors.surfaceWhite,
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.tealPrimary,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.tealPrimary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: '# Channels (${groupChannels.length})'),
                Tab(text: 'Direct (${filteredContacts.length})'),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ErrorStateView(message: _error!, onRetry: _load)
                    : TabBarView(
                        controller: _tabs,
                        children: [
                          RefreshIndicator(
                            onRefresh: _load,
                            child: groupChannels.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.tag_rounded,
                                        title: 'No Channels Found',
                                        subtitle: 'Create a channel or clear your search.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                                    itemCount: groupChannels.length,
                                    itemBuilder: (_, idx) {
                                      final c = groupChannels[idx];
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: ExecutiveCard(
                                          onTap: () => _openChannel(c),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 42,
                                                height: 42,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  color: AppColors.tealSoft,
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: const Icon(Icons.tag_rounded,
                                                    color: AppColors.tealPrimary),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '#${c['name'] ?? ''}',
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    Text(
                                                      (c['last_message'] ??
                                                              c['description'] ??
                                                              'Open conversation')
                                                          .toString(),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 12.5,
                                                        color: AppColors.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Text(
                                                '${c['member_count'] ?? 0}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Icon(Icons.chevron_right,
                                                  color: AppColors.textMuted),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          RefreshIndicator(
                            onRefresh: _load,
                            child: filteredContacts.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.people_outline,
                                        title: 'No Contacts Found',
                                        subtitle: 'Active team members appear here for 1-on-1 chat.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                                    itemCount: filteredContacts.length,
                                    itemBuilder: (_, idx) {
                                      final person = filteredContacts[idx];
                                      final uid = Formatters.toInt(person['id']);
                                      final isOnline = _onlineUsers.contains(uid);
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: ExecutiveCard(
                                          onTap: () => _startDm(person),
                                          child: Row(
                                            children: [
                                              Stack(
                                                alignment: Alignment.bottomRight,
                                                children: [
                                                  AvatarBadge(
                                                      name: (person['name'] ?? '').toString()),
                                                  Container(
                                                    width: 11,
                                                    height: 11,
                                                    decoration: BoxDecoration(
                                                      color: isOnline
                                                          ? AppColors.emerald
                                                          : AppColors.textMuted,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                          color: Colors.white, width: 2),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      (person['name'] ?? '').toString(),
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 14.5,
                                                      ),
                                                    ),
                                                    Text(
                                                      (person['designation'] ??
                                                              Formatters.label(
                                                                  person['role']?.toString()))
                                                          .toString(),
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: AppColors.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const Icon(Icons.chat_bubble_outline_rounded,
                                                  size: 19, color: AppColors.tealPrimary),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatThread(Map<String, dynamic> ch) {
    final isDm = ch['type'] == 'direct';
    final chName = isDm ? (ch['name'] ?? 'Direct Chat').toString() : '#${ch['name'] ?? 'channel'}';
    final myId = widget.session.userId;
    final chId = Formatters.toInt(ch['id']);

    return Column(
      children: [
        Container(
          color: AppColors.surfaceWhite,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  _socket?.emit('leave_channel', chId);
                  setState(() => _activeChannel = null);
                },
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chName,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    Text(
                      _typingUser != null
                          ? '$_typingUser is typing...'
                          : '${ch['member_count'] ?? 1} members',
                      style: TextStyle(
                        fontSize: 12,
                        color: _typingUser != null ? AppColors.tealPrimary : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _openChannel(ch),
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh Messages',
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loadingMessages
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.chat_outlined,
                      title: 'No Messages Yet',
                      subtitle: 'Say hello to start the conversation.',
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      itemCount: _messages.length,
                      itemBuilder: (_, idx) {
                        final m = _messages[idx];
                        final isMine = myId != null && Formatters.toInt(m['userId']) == myId;
                        return Align(
                          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.78,
                            ),
                            decoration: BoxDecoration(
                              color: isMine ? AppColors.navyMid : AppColors.surfaceWhite,
                              borderRadius: BorderRadius.circular(16),
                              border: isMine ? null : Border.all(color: AppColors.borderSlate),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isMine) ...[
                                  Text(
                                    (m['userName'] ?? 'Team').toString(),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.tealPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                ],
                                Text(
                                  (m['message'] ?? '').toString(),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isMine ? Colors.white : AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  Formatters.timeHHmm(m['createdAt']),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: isMine ? Colors.white60 : AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
        Container(
          color: AppColors.surfaceWhite,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _msgCtrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  onChanged: (_) {
                    if (_socketConnected && _socket != null) {
                      _socket!.emit('typing', {'channelId': chId});
                      _typingTimer?.cancel();
                      _typingTimer = Timer(const Duration(seconds: 2), () {
                        _socket?.emit('stop_typing', {'channelId': chId});
                      });
                    }
                  },
                  decoration: const InputDecoration(
                    hintText: 'Write a message...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _sendMessage,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                child: const Icon(Icons.send_rounded, size: 19),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
