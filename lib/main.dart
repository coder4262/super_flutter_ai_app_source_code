import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// ---------------- CONFIG ----------------

const String geminiApiKey = 'AIzaSyBDCOYhh8DxD_sBqqQm5_XYK1LukXEmmt0';

class ChatModel {
  final String id;
  final String name;
  final String description;
  final String geminiModel;

  const ChatModel({
    required this.id,
    required this.name,
    required this.description,
    required this.geminiModel,
  });
}

const List<ChatModel> chatModels = [
  ChatModel(
    id: 'llama3-70b',
    name: 'Llama 3 70B',
    description: 'A powerful and versatile model, great for complex reasoning and coding.',
    geminiModel: 'gemini-2.5-pro',
  ),
  ChatModel(
    id: 'mixtral-8x7b',
    name: 'Mixtral 8x7B',
    description: 'A sparse mixture-of-experts model known for its efficiency and speed.',
    geminiModel: 'gemini-2.5-flash',
  ),
  ChatModel(
    id: 'phi-3-mini',
    name: 'Phi-3 Mini',
    description: 'A lightweight yet capable model, perfect for quick tasks and summarisation.',
    geminiModel: 'gemini-2.5-flash',
  ),
  ChatModel(
    id: 'gemma-7b',
    name: 'Gemma 7B',
    description: 'A state-of-the-art open model from Google, balanced for performance.',
    geminiModel: 'gemini-2.5-flash',
  ),
];

/// ------------- GEMINI CLIENT (simplified) -------------

class GeminiClient {
  final String apiKey;

  GeminiClient(this.apiKey);

  Future<String> sendMessage({
    required String model,
    required List<Map<String, dynamic>> history,
    required String message,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$model:generateContent',
      {'key': apiKey},
    );

    final contents = <Map<String, dynamic>>[
      ...history,
      {
        'role': 'user',
        'parts': [
          {'text': message},
        ],
      },
    ];

    final body = jsonEncode({
      'contents': contents,
    });

    final res = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
      },
      body: body,
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Gemini error: ${res.statusCode} ${res.body}');
    }/// oops!!

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List<dynamic>?;

    if (candidates == null || candidates.isEmpty) {
      throw Exception('No candidates returned from Gemini.');
    }

    final content = candidates.first['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;

    if (parts == null || parts.isEmpty) {
      throw Exception('No parts in Gemini response.');
    }

    final buffer = StringBuffer();
    for (final part in parts) {
      final text = part['text'];
      if (text is String) buffer.write(text);
    }

    final result = buffer.toString().trim();
    if (result.isEmpty) {
      throw Exception('Empty response from Gemini.');
    }

    return result;
  }
}

/// ---------------- DATA MODELS ----------------
/// ---------------- DATA -----------------------
class ChatMessage {
  final String role; // "user" or "model"
  final String content;
  final bool isLoading;

  ChatMessage({
    required this.role,
    required this.content,
    this.isLoading = false,
  });
}

/// ---------------- UI ----------------

void main() {
  runApp(const OpenSourceAIChatHubApp());
}

class OpenSourceAIChatHubApp extends StatelessWidget {
  const OpenSourceAIChatHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Open Source AI Chat Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF111827), // gray-900
        textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: Colors.grey[100],
          displayColor: Colors.grey[100],
        ),
      ),
      home: const ChatHubScreen(),
    );
  }
}

class ChatHubScreen extends StatefulWidget {
  const ChatHubScreen({super.key});

  @override
  State<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends State<ChatHubScreen> {
  ChatModel selectedModel = chatModels[0];
  final List<ChatMessage> messages = [];
  bool isLoading = false;
  String? error;
  final GeminiClient client = GeminiClient(geminiApiKey);
  final TextEditingController inputController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  // Simple chat history preserved as Gemini contents
  final List<Map<String, dynamic>> geminiHistory = [];

  @override
  void didUpdateWidget(covariant ChatHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  @override
  void initState() {
    super.initState();
  }

  void _onSelectModel(ChatModel model) {
    setState(() {
      selectedModel = model;
      messages.clear();
      geminiHistory.clear();
      error = null;
    });
  }

  Future<void> _sendMessage() async {
    final text = inputController.text.trim();
    if (text.isEmpty || isLoading) return;

    setState(() {
      error = null;
      isLoading = true;
      messages.add(ChatMessage(role: 'user', content: text));
      messages.add(ChatMessage(role: 'model', content: '...', isLoading: true));
    });

    _scrollToBottom();

    try {
      final responseText = await client.sendMessage(
        model: selectedModel.geminiModel,
        history: List<Map<String, dynamic>>.from(geminiHistory),
        message: text,
      );

      geminiHistory.add({
        'role': 'user',
        'parts': [
          {'text': text},
        ],
      });
      geminiHistory.add({
        'role': 'model',
        'parts': [
          {'text': responseText},
        ],
      });

      setState(() {
        final idx =
            messages.indexWhere((m) => m.isLoading && m.role == 'model');
        if (idx != -1) {
          messages[idx] = ChatMessage(role: 'model', content: responseText);
        } else {
          messages.add(ChatMessage(role: 'model', content: responseText));
        }
        inputController.clear();
      });
    } catch (e) {
      setState(() {
        error = 'Error: ${e.toString()}';
        messages.removeWhere((m) => m.isLoading && m.role == 'model');
      });
    } finally {
      setState(() {
        isLoading = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.animateTo(
        scrollController.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          const _Header(),
          Expanded(
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 280,
                  child: _Sidebar(
                    models: chatModels,
                    selectedModel: selectedModel,
                    onSelectModel: _onSelectModel,
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  color: Color(0xFF374151), // gray-700
                ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: _ChatArea(
                          controller: scrollController,
                          messages: messages,
                          model: selectedModel,
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Text(
                            error!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      _InputBar(
                        controller: inputController,
                        isLoading: isLoading,
                        onSend: _sendMessage,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ----------------HEADER ----------------

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Color(0xFF111827), // gray-900
        border: Border(
          bottom: BorderSide(
            color: Color(0xFF374151), // gray-700
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  Color(0xFF22D3EE), // cyan-400
                  Color(0xFF3B82F6), // blue-500
                ],
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'Open Source AI Chat Hub',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFFF9FAFB), // gray-50
            ),
          ),
        ],
      ),
    );
  }
}

/// ---------------- SIDEBAR ----------------

class _Sidebar extends StatelessWidget {
  final List<ChatModel> models;
  final ChatModel selectedModel;
  final void Function(ChatModel) onSelectModel;

  const _Sidebar({
    required this.models,
    required this.selectedModel,
    required this.onSelectModel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111827), // gray-900
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select a Model',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFFE5E7EB), // gray-200
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.separated(
              itemCount: models.length,
              separatorBuilder: (_, _),
              itemBuilder: (context, index) {
                final model = models[index];
                final bool selected = model.id == selectedModel.id;
                return Material(
                  color: selected
                      ? const Color(0xFF2563EB).withOpacity(0.3)
                      : const Color(0xFF1F2937).withOpacity(0.5),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onSelectModel(model),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            model.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFFF9FAFB),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            model.description,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF), // gray-400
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
        ],
      ),
    );
  }
}

/// ---------------- CHAT AREA ----------------

class _ChatArea extends StatelessWidget {
  final ScrollController controller;
  final List<ChatMessage> messages;
  final ChatModel model;

  const _ChatArea({
    required this.controller,
    required this.messages,
    required this.model,
  });

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) {
      return _EmptyChat(model: model);
    }

    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.all(16),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final msg = messages[index];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: _ChatBubble(message: msg),
        );
      },
    );
  }
}

class _EmptyChat extends StatelessWidget {
  final ChatModel model;

  const _EmptyChat({required this.model});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF22D3EE), // cyan-400
                    Color(0xFF3B82F6), // blue-500
                  ],
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                ),
              ),
              child: const Icon(
                Icons.bolt_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Chat with ${model.name}',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: Color(0xFFF9FAFB),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              model.description,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF9CA3AF),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'You can start the conversation by typing in the message box below.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final alignment = isUser ? Alignment.centerRight : Alignment.centerLeft;

    final bubbleColor = isUser
        ? const Color(0xFF2563EB) // blue-600
        : const Color(0xFF1F2937); // gray-800
    final textColor = isUser ? Colors.white : const Color(0xFFE5E7EB);

    return Align(
      alignment: alignment,
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            const _ModelAvatar(),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft:
                      Radius.circular(isUser ? 18 : 4), // mimic rounded-bl-lg
                  bottomRight:
                      Radius.circular(isUser ? 4 : 18), // rounded-br-lg
                ),
              ),
              child: message.isLoading
                  ? const _TypingIndicator()
                  : SelectableText(
                      message.content,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13,
                      ),
                    ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            const _UserAvatar(),
          ],
        ],
      ),
    );
  }
}

class _ModelAvatar extends StatelessWidget {
  const _ModelAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            Color(0xFF22D3EE),
            Color(0xFF3B82F6),
          ],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
      ),
      child: const Icon(
        Icons.bolt_rounded,
        color: Colors.white,
        size: 18,
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFF4B5563), // gray-600
      ),
      child: const Icon(
        Icons.person,
        color: Colors.white,
        size: 18,
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: const [
        _Dot(delay: 0),
        SizedBox(width: 4),
        _Dot(delay: 200),
        SizedBox(width: 4),
        _Dot(delay: 400),
      ],
    );
  }
}

class _Dot extends StatefulWidget {
  final int delay;

  const _Dot({required this.delay});

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _opacity = 
        Tween<double>(begin: 0.2, end: 1.0).animate(CurvedAnimation(
          parent: _controller,
          curve: Curves.easeInOut,
        ));

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _controller.repeat(reverse: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: Color(0xFF9CA3AF),
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// ---------------- INPUT BAR ----------------

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;

  const _InputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF111827), // gray-900
        border: Border(
          top: BorderSide(
            color: Color(0xFF374151), // gray-700
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 120),
              child: TextField(
                controller: controller,
                maxLines: null,
                minLines: 1,
                style: const TextStyle(
                  color: Color(0xFFE5E7EB),
                  fontSize: 14,
                ),
                decoration: const InputDecoration(
                  hintText: 'Type your message here...',
                  hintStyle: TextStyle(
                    color: Color(0xFF6B7280),
                  ),
                  filled: true,
                  fillColor: Color(0xFF1F2937), // gray-800
                  contentPadding: EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            height: 44,
            child: ElevatedButton(
              onPressed: isLoading ? null : onSend,
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: isLoading
                    ? const Color(0xFF4B5563) // disabled grey
                    : const Color(0xFF2563EB), // blue-600
                shape: const CircleBorder(),
              ),
              child: const Icon(
                Icons.send,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
