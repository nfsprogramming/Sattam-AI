import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'generate_document_screen.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_panel.dart';
import '../services/supabase_service.dart';
import '../widgets/ai_consent_dialog.dart';

class ChatMessage {
  final String role;
  String content;
  String? status;
  String thinking;
  List<String> sources;
  bool showDetails;
  bool isStreaming;
  final DateTime timestamp;

  ChatMessage({
    required this.role,
    required this.content,
    this.status,
    this.thinking = '',
    this.sources = const [],
    this.showDetails = false,
    this.isStreaming = false,
  }) : timestamp = DateTime.now();
}

class ChatScreen extends StatefulWidget {
  final String? initialQuery;
  final VoidCallback? onBackTap;
  const ChatScreen({super.key, this.initialQuery, this.onBackTap});

  @override
  ChatScreenState createState() => ChatScreenState();
}

class ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  bool _cancelStream = false;
  String? _sessionId;

  GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();

  static const String _apiBase = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'https://sattam-ai-qr4d.onrender.com',
  );

  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickImage(ImageSource source) async {
    final XFile? image = await _picker.pickImage(source: source);
    if (image != null) {
      setState(() {
        _selectedImage = File(image.path);
      });
    }
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }
  final List<Map<String, String>> _quickChips = [
    {'label': 'Unpaid Salary 💰', 'query': 'What are my rights if my employer refuses to pay my salary?'},
    {'label': 'Rent Dispute 🏠', 'query': 'My landlord is refusing to return my security deposit. What can I do?'},
    {'label': 'Police FIR 👮', 'query': 'How do I file a police FIR and what are my rights during arrest?'},
    {'label': 'Document Review 📄', 'query': 'What documents do I need for a property purchase in India?'},
  ];

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      setState(() {});
    });
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _controller.text = widget.initialQuery!;
        _sendMessage();
      });
    }
  }

  /// Called by MainScreen to send a query from the home search bar
  void sendExternalQuery(String query) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.text = query;
      _sendMessage();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadSession(String sessionId) async {
    setState(() => _isLoading = true);
    try {
      final history = await SupabaseService.getMessages(sessionId);
      setState(() {
        _sessionId = sessionId;
        _messages.clear();
        for (var msg in history) {
          _messages.add(ChatMessage(role: msg['role'], content: msg['content']));
        }
        _listKey = GlobalKey<AnimatedListState>();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
    } catch (e) {
      // ignore
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startNewChat() {
    setState(() {
      _sessionId = null;
      _messages.clear();
      _listKey = GlobalKey<AnimatedListState>();
    });
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _sendMessage([String? quickText]) async {
    final text = quickText ?? _controller.text.trim();
    if ((text.isEmpty && _selectedImage == null) || _isLoading) return;

    final consented = await ensureAiConsent(
      context,
      dataDescription: 'your chat message, up to 6 recent messages in this chat, and any attached image',
    );
    if (!consented || !mounted) return;

    if (_sessionId == null) {
      try {
        _sessionId = await SupabaseService.createChatSession(
          title: text.length > 30 ? '${text.substring(0, 30)}...' : text
        );
      } catch (_) {}
    }

    _controller.clear();
    _focusNode.unfocus();
    
    _messages.add(ChatMessage(role: 'user', content: text));
    _listKey.currentState?.insertItem(_messages.length - 1, duration: const Duration(milliseconds: 350));
    
    if (_sessionId != null) {
      SupabaseService.saveMessage(sessionId: _sessionId!, role: 'user', content: text).catchError((_) {});
    }
    
    setState(() {
      _isLoading = true;
      _cancelStream = false;
    });
    _scrollToBottom();

    final aiMessage = ChatMessage(
      role: 'ai',
      content: '',
      status: 'Thinking…',
      isStreaming: true,
    );
    _messages.add(aiMessage);
    _listKey.currentState?.insertItem(_messages.length - 1, duration: const Duration(milliseconds: 350));
    setState(() {});

    try {
      final request = http.Request('POST', Uri.parse('$_apiBase/chat/stream'));
      request.headers['Content-Type'] = 'application/json';
      final token = SupabaseService.client.auth.currentSession?.accessToken;
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      String? base64Image;
      if (_selectedImage != null) {
        final bytes = await _selectedImage!.readAsBytes();
        base64Image = base64Encode(bytes);
      }

      final earlier = _messages.take(_messages.length - 2).where((m) => m.content.isNotEmpty).toList();
      final historyList = earlier.skip(earlier.length > 6 ? earlier.length - 6 : 0).map((m) => {
        'role': m.role == 'user' ? 'user' : 'assistant',
        'content': m.content,
      }).toList();

      final requestBody = {
        'query': text,
        'history': historyList,
      };
      
      if (base64Image != null) {
        requestBody['base64_image'] = base64Image;
      }

      request.body = jsonEncode(requestBody);
      
      setState(() {
        _selectedImage = null;
      });

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
        onTimeout: () =>
            throw Exception('timeout'),
      );

      if (streamedResponse.statusCode != 200) {
        setState(() {
          aiMessage.content = switch (streamedResponse.statusCode) {
            401 => 'Your session has expired. Please sign in again.',
            429 => 'Too many questions at once. Please wait a minute and try again.',
            _ => 'Sattam AI is unavailable right now. Please try again shortly.',
          };
          aiMessage.isStreaming = false;
          _isLoading = false;
        });
        return;
      }

      await for (final line in streamedResponse.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (_cancelStream) break;
        
          if (line.startsWith('data: ')) {
            final jsonStr = line.substring(6).trim();
            if (jsonStr.isEmpty) continue;
            try {
              final data = jsonDecode(jsonStr);
              if (data['done'] == true) {
                setState(() {
                  aiMessage.status = null;
                  aiMessage.isStreaming = false;
                  _isLoading = false;
                });
              } else if (data['error'] != null) {
                setState(() {
                  aiMessage.status = null;
                  aiMessage.content += '\n\n*Error: ${data['error']}*';
                  aiMessage.isStreaming = false;
                  _isLoading = false;
                });
              } else if (data['status'] != null) {
                setState(() {
                  aiMessage.status = data['status'] as String;
                  if (data['sources'] is List) {
                    aiMessage.sources = (data['sources'] as List).map((e) => e.toString()).toList();
                  }
                });
                _scrollToBottom();
              } else if (data['thinking'] != null) {
                setState(() {
                  aiMessage.thinking += data['thinking'] as String;
                });
                _scrollToBottom();
              } else if (data['token'] != null) {
                setState(() {
                  aiMessage.status = null;
                  aiMessage.content += data['token'] as String;
                });
                _scrollToBottom();
              }
            } catch (_) {}
          }
      }

      if (_cancelStream) {
        setState(() {
          if (aiMessage.content.isNotEmpty) {
            aiMessage.content += '\n\n';
          }
          aiMessage.content += '*[Operation cancelled by user]*';
        });
      }

      setState(() {
        aiMessage.isStreaming = false;
        _isLoading = false;
      });
      
      if (_sessionId != null && aiMessage.content.isNotEmpty) {
        SupabaseService.saveMessage(sessionId: _sessionId!, role: 'ai', content: aiMessage.content).catchError((_) {});
      }
    } catch (e) {
      setState(() {
        aiMessage.content = '**Could not connect**\n\nCheck your internet connection and try again. The server can take a minute to wake up.';
        aiMessage.isStreaming = false;
        _isLoading = false;
      });
      if (_sessionId != null) {
        SupabaseService.saveMessage(sessionId: _sessionId!, role: 'ai', content: aiMessage.content).catchError((_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      resizeToAvoidBottomInset: true,
      appBar: _buildAppBar(),
      endDrawer: _buildHistoryDrawer(),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty ? _buildEmptyState() : _buildMessageList(),
          ),
          if (_messages.isNotEmpty && !_isLoading) _buildSuggestionChips(),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildHistoryDrawer() {
    return Drawer(
      backgroundColor: context.colors.surface,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Chats', style: AppTheme.font(color: context.colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: context.colors.textPrimary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(color: context.colors.borderSubtle),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: SupabaseService.getChatSessions(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(child: CircularProgressIndicator(color: context.colors.primary));
                  }
                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(
                      child: Text('No past conversations', style: AppTheme.font(color: context.colors.textMuted)),
                    );
                  }
                  return ListView.builder(
                    itemCount: snapshot.data!.length,
                    itemBuilder: (context, index) {
                      final session = snapshot.data![index];
                      final sessionId = session['id'].toString();
                      final isActive = sessionId == _sessionId;
                      return ListTile(
                        leading: Icon(Icons.chat_bubble_outline_rounded, color: context.colors.textMuted, size: 20),
                        title: Text(
                          session['title'] ?? 'New Conversation',
                          style: AppTheme.font(
                            color: isActive ? context.colors.primary : context.colors.textPrimary,
                            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: context.colors.sosRed, size: 20),
                          tooltip: 'Delete chat',
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (dialogCtx) => AlertDialog(
                                backgroundColor: dialogCtx.colors.surface,
                                title: Text('Delete Chat?', style: AppTheme.font(color: dialogCtx.colors.textPrimary, fontWeight: FontWeight.bold)),
                                content: Text(
                                  'This will permanently delete this conversation and all its messages.',
                                  style: AppTheme.font(color: dialogCtx.colors.textMuted),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dialogCtx, false),
                                    child: Text('Cancel', style: AppTheme.font(color: dialogCtx.colors.textPrimary)),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(dialogCtx, true),
                                    child: Text('Delete', style: AppTheme.font(color: dialogCtx.colors.sosRed, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            try {
                              await SupabaseService.deleteChatSession(sessionId);
                              if (!mounted) return;
                              if (isActive) {
                                _startNewChat();
                              } else {
                                setState(() {});
                              }
                            } catch (_) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(content: Text('Could not delete chat. Please try again.')),
                                );
                              }
                            }
                          },
                        ),
                        tileColor: isActive ? context.colors.primary.withValues(alpha: 0.1) : Colors.transparent,
                        onTap: () {
                          Navigator.pop(context);
                          _loadSession(sessionId);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.burgundy,
      elevation: 0,
      centerTitle: true,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: AppTheme.ivory),
        onPressed: () {
          if (widget.onBackTap != null) {
            widget.onBackTap!();
          } else if (Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        },
      ),
      title: Text(
        'Ask AI',
        style: AppTheme.font(
          color: AppTheme.ivory,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.add_rounded, color: AppTheme.ivory),
          tooltip: 'New Chat',
          onPressed: _startNewChat,
        ),
        Builder(
          builder: (ctx) => IconButton(
            icon: Icon(Icons.history_rounded, color: AppTheme.ivory),
            tooltip: 'Chats',
            onPressed: () => Scaffold.of(ctx).openEndDrawer(),
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestionChips() {
    return Container(
      height: 48,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        physics: const BouncingScrollPhysics(),
        children: [
          _buildChip('Yes, generate'),
          const SizedBox(width: 8),
          _buildChip('Explain relevant laws'),
        ],
      ),
    );
  }

  Widget _buildChip(String label) {
    return ActionChip(
      onPressed: () {
        if (label == 'Yes, generate') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const GenerateDocumentScreen(),
            ),
          );
        } else {
          _controller.text = label;
          _sendMessage();
        }
      },
      backgroundColor: context.colors.primary.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.colors.primary.withValues(alpha: 0.3)),
      ),
      label: Text(
        label,
        style: AppTheme.font(
          color: context.colors.primary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 40),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: context.colors.primaryContainer.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.colors.primaryContainer.withValues(alpha: 0.25)),
            ),
            child: Icon(Icons.balance_rounded, color: context.colors.primary, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            'Legal Guidance in Every Tongue',
            style: AppTheme.font(
              color: context.colors.textPrimary,
              fontSize: 22,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Ask me about Labour Law, Property, or\nFamily disputes. I speak English and தமிழ்.',
            style: AppTheme.font(
              color: context.colors.textMuted,
              fontSize: 13,
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _quickChips.map((chip) {
              return GestureDetector(
                onTap: () => _sendMessage(chip['query']),
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  borderRadius: BorderRadius.circular(50),
                  child: Text(
                    chip['label']!,
                    style: AppTheme.font(
                      color: context.colors.textOnSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    return AnimatedList(
      key: _listKey,
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      initialItemCount: _messages.length,
      itemBuilder: (context, index, animation) {
        return SizeTransition(
          sizeFactor: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          alignment: Alignment.bottomCenter,
          child: FadeTransition(
            opacity: animation,
            child: _buildBubble(_messages[index]),
          ),
        );
      },
    );
  }

  Widget _buildBubble(ChatMessage msg) {
    final isUser = msg.role == 'user';
    final timeStr =
        '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')} ${msg.timestamp.hour >= 12 ? 'PM' : 'AM'}';

    if (isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.82),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8E2C48), Color(0xFF4E1426)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(4),
                ),
                boxShadow: [
                  BoxShadow(
                    color: context.colors.primaryContainer.withValues(alpha: 0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: Text(
                msg.content,
                style: AppTheme.font(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.6,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(timeStr,
                style: TextStyle(
                    color: context.colors.textMuted, fontSize: 10)),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.92),
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerHigh.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.colors.borderStrong),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                )
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // SattamAI Avatar Header
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: context.colors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.balance_rounded, color: AppTheme.gold, size: 16),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'SattamAI',
                        style: AppTheme.font(
                          color: context.colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Live progress / analyzed documents trail
                  if (msg.sources.isNotEmpty || msg.thinking.isNotEmpty || (msg.isStreaming && msg.status != null))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: (msg.sources.isNotEmpty || msg.thinking.isNotEmpty)
                                ? () => setState(() => msg.showDetails = !msg.showDetails)
                                : null,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: context.colors.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: context.colors.borderStrong.withValues(alpha: 0.7)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (msg.isStreaming && msg.content.isEmpty)
                                    SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: context.colors.primary,
                                      ),
                                    )
                                  else
                                    Icon(Icons.menu_book_rounded, size: 14, color: context.colors.secondary),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      (msg.isStreaming && msg.status != null)
                                          ? msg.status!
                                          : 'Analyzed ${msg.sources.length} legal document${msg.sources.length == 1 ? '' : 's'}',
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.font(
                                        color: context.colors.textOnSurfaceVariant,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (msg.sources.isNotEmpty || msg.thinking.isNotEmpty) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      msg.showDetails
                                          ? Icons.keyboard_arrow_up_rounded
                                          : Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: context.colors.textMuted,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (msg.showDetails || (msg.isStreaming && msg.content.isEmpty && msg.sources.isNotEmpty)) ...[
                            const SizedBox(height: 8),
                            if (msg.sources.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: msg.sources
                                    .map((s) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: context.colors.primaryContainer.withValues(alpha: 0.08),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: context.colors.borderStrong.withValues(alpha: 0.5)),
                                          ),
                                          child: Text(
                                            s,
                                            style: AppTheme.font(
                                              color: context.colors.textPrimary,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ))
                                    .toList(),
                              ),
                            if (msg.thinking.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                msg.thinking,
                                style: AppTheme.font(
                                  color: context.colors.textMuted,
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  // Content
                  if (msg.content.isEmpty && msg.isStreaming)
                    const _TypingDots()
                  else
                    MarkdownBody(
                      data: msg.content,
                      styleSheet: MarkdownStyleSheet(
                        p: AppTheme.font(
                          color: context.colors.textPrimary,
                          fontSize: 14,
                          height: 1.7,
                        ),
                        h2: AppTheme.font(
                          color: context.colors.primary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 2.2,
                        ),
                        h3: AppTheme.font(
                          color: context.colors.secondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 2.0,
                        ),
                        strong: AppTheme.font(
                          color: context.colors.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                        em: AppTheme.font(
                          color: context.colors.textMuted,
                          fontStyle: FontStyle.italic,
                          fontSize: 12,
                        ),
                        listBullet: TextStyle(color: context.colors.primary),
                        blockquotePadding: const EdgeInsets.all(10),
                        blockquoteDecoration: BoxDecoration(
                          color: context.colors.surfaceContainer,
                          border: Border(
                            left: BorderSide(color: context.colors.primaryContainer, width: 3),
                          ),
                        ),
                      ),
                    ),
                  if (msg.isStreaming && msg.content.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const _TypingDots(),
                  ],
                  const SizedBox(height: 12),
                  // Timestamp
                  if (!msg.isStreaming)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '9:30 AM',
                              style: AppTheme.font(
                                color: context.colors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.done_all_rounded, color: context.colors.textMuted, size: 12),
                          ],
                        ),
                      ),
                    ),
                  // Actions bar (only when complete)
                  if (!msg.isStreaming && msg.content.isNotEmpty)
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          _ActionBtn(
                            icon: Icons.bookmark_border_rounded,
                            label: 'Save',
                            onTap: () {},
                          ),
                          const SizedBox(width: 16),
                          _ActionBtn(
                            icon: Icons.content_copy_rounded,
                            label: 'Copy',
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: msg.content));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Copied to clipboard'),
                                  duration: const Duration(seconds: 1),
                                  backgroundColor: context.colors.surfaceContainerHigh,
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 16),
                          _ActionBtn(
                            icon: Icons.insights_rounded,
                            label: 'Analyze',
                            onTap: () {},
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'SattamAI • $timeStr',
            style: TextStyle(color: context.colors.textMuted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  void _showAttachmentMenu() {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: 'Attachment Menu',
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.bottomLeft,
          child: Container(
            width: 260,
            margin: EdgeInsets.only(left: 16, bottom: bottomInset + 85),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF2A141B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF4A2A34), width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                )
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildPopupItem(
                    icon: Icons.attach_file_rounded,
                    title: 'Add photos & files',
                    subtitle: 'Upload from device',
                    onTap: () {
                      Navigator.pop(context);
                      _pickImage(ImageSource.gallery);
                    },
                  ),
                  _buildPopupItem(
                    icon: Icons.camera_alt_outlined,
                    title: 'Take a photo',
                    onTap: () {
                      Navigator.pop(context);
                      _pickImage(ImageSource.camera);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curvedAnimation = CurvedAnimation(
          parent: animation, 
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return Transform.scale(
          scale: 0.95 + (0.05 * curvedAnimation.value),
          alignment: const Alignment(-0.8, 1.0), // Anchors scale effect near the + button
          child: FadeTransition(
            opacity: curvedAnimation,
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildPopupItem({required IconData icon, required String title, String? subtitle, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFF4A2A34),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.font(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.font(
                        color: const Color(0xFFA8959A),
                        fontSize: 13,
                      ),
                    ),
                  ]
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _stopGeneration() {
    setState(() {
      _cancelStream = true;
      _isLoading = false;
    });
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            context.colors.bgBase.withValues(alpha: 0.0),
            context.colors.bgBase,
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: context.colors.borderStrong, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectedImage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8, left: 8),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(_selectedImage!, height: 60, width: 60, fit: BoxFit.cover),
                          ),
                          Positioned(
                            right: -10,
                            top: -10,
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedImage = null),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: context.colors.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, color: AppTheme.ivory, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Circular + button
                      GestureDetector(
                        onTap: _showAttachmentMenu,
                        child: Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: context.colors.surfaceContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.add_rounded, color: context.colors.primary, size: 24),
                        ),
                      ),
                      // Text field
                      Expanded(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          alignment: Alignment.centerLeft,
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            cursorColor: context.colors.primary,
                            style: AppTheme.font(
                              color: context.colors.textPrimary,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Ask anything',
                              hintStyle: AppTheme.font(
                                color: context.colors.textMuted,
                                fontSize: 15,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 9),
                            ),
                            maxLines: 8,
                            minLines: 1,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                          ),
                        ),
                      ),
                      // Send / Stop
                      Container(
                        height: 40,
                        alignment: Alignment.center,
                        margin: const EdgeInsets.only(left: 4),
                        child: GestureDetector(
                          onTap: _isLoading 
                              ? _stopGeneration 
                              : (_controller.text.trim().isEmpty && _selectedImage == null ? null : () => _sendMessage()),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _isLoading 
                              ? Colors.transparent 
                              : (_controller.text.trim().isEmpty && _selectedImage == null
                                  ? context.colors.surfaceContainer
                                  : context.colors.primaryContainer),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: _isLoading
                              ? Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: context.colors.primary,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: context.colors.primary,
                                        borderRadius: BorderRadius.circular(1.5),
                                      ),
                                    ),
                                  ],
                                )
                              : Icon(
                                  Icons.arrow_upward_rounded,
                                  color: _controller.text.trim().isEmpty && _selectedImage == null
                                      ? context.colors.textMuted
                                      : AppTheme.ivory,
                                  size: 20,
                                ),
                        ), // Center
                      ), // AnimatedContainer
                    ), // GestureDetector
                  ), // Container
                ], // Row children
              ), // Row
            ], // Column children
          ), // Column
        ), // Container
        const SizedBox(height: 6),
        Text(
          'AI legal info only — not a substitute for a qualified lawyer.',
          textAlign: TextAlign.center,
          style: AppTheme.font(
            color: context.colors.textMuted,
            fontSize: 11,
          ),
        ),
              ],
            ),
      ), // ConstrainedBox
    ), // Center
  ), // SafeArea
); // Container
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: context.colors.textMuted, size: 16),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: context.colors.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) {
            final t = (_ctrl.value - i * 0.15).clamp(0.0, 1.0);
            return Container(
              margin: const EdgeInsets.only(right: 4),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: 0.3 + t * 0.7),
                shape: BoxShape.circle,
              ),
            );
          },
        );
      }),
    );
  }
}
