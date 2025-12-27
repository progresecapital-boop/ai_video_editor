import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/chat_controller.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/project_controller.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/editor_controller.dart';
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';
import 'dart:convert';

class ChatInterface extends ConsumerStatefulWidget {
  const ChatInterface({super.key});

  @override
  ConsumerState<ChatInterface> createState() => _ChatInterfaceState();
}

class _ChatInterfaceState extends ConsumerState<ChatInterface> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 200,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatControllerProvider);
    final project = ref.watch(projectControllerProvider).selectedProject;

    ref.listen(chatControllerProvider, (previous, next) {
      if (next.messages.length > (previous?.messages.length ?? 0)) {
        Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
      }
    });

    if (project == null) {
       return const Center(child: Text('Select or create a project to start.', style: TextStyle(color: Colors.white54)));
    }

    return Column(
      children: [
        // Header
        Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: const BoxDecoration(
            color: Color(0xFF151F32),
            border: Border(bottom: BorderSide(color: Colors.white10)),
          ),
          child: Row(
            children: [
              Text('Projects', style: GoogleFonts.inter(color: Colors.grey)),
              const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
              Text(project.name, style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
            ],
          ),
        ),

        // Chat Area
        Expanded(
          child: Container(
            color: const Color(0xFF151F32), // Dark bg
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(24),
              itemCount: chatState.messages.length + (chatState.isProcessing ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == chatState.messages.length) {
                   return _ProcessingBubble(status: chatState.statusMessage, progress: chatState.currentProgress);
                }
                final message = chatState.messages[index];
                return _MessageBubble(message: message);
              },
            ),
          ),
        ),

        // Input Area
        _InputArea(enabled: !chatState.isProcessing),
      ],
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  final ChatMessage message;
  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUser = message.isUser;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFFFF6B8B), Colors.purple]),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.smart_toy, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 16),
          ],
          
          if (isUser) const Spacer(), // Push to right if simple

          Flexible(
            child: Column(
              crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                  if (isUser) ...[
                     const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                            CircleAvatar(
                                radius: 16,
                                backgroundImage: NetworkImage('https://lh3.googleusercontent.com/aida-public/AB6AXuB9D8M9QXfNLwIN3-6F-8lD7T_Ej1DNQAVYuyUX0i-TG_wZJyA0KubvKQ0jXptBPZ-RhZ8EiF2XCmCh9JmjAnK_eYuXT9TyheceRikn4Sfyc7OT4ipE516awncb7cJcqOcq5HDtzDttU1UbcLp4_edyzXjvR9aeS7wPFh-RVLze4NCBvBSY4hgb43LrH0biYazpYwJ0zeg4iGmnhemfRY8KaKzkbRsh4b95ioe4EBCBWJQ4hz2APsP0PXsWp6Jv3yrMy5yoYoq_BqU'),
                            ),
                        ],
                     ),
                     const SizedBox(height: 8),
                  ],
                 
                 Container(
                   padding: const EdgeInsets.all(16),
                   decoration: BoxDecoration(
                     color: isUser ? const Color(0xFF6366F1) : const Color(0xFF233044), // Indigo vs Dark Grey
                     borderRadius: BorderRadius.only(
                       topLeft: const Radius.circular(16),
                       topRight: const Radius.circular(16),
                       bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
                       bottomRight: isUser ? Radius.zero : const Radius.circular(16),
                     ),
                   ),
                   child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          SelectionArea(
                            child: Text(
                                message.content,
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 15,
                                  height: 1.5,
                                ),
                            ),
                          ),
                          
                          if (message.videoPath != null) ...[
                              const SizedBox(height: 12),
                              _VideoPreview(
                                videoPath: message.videoPath!,
                                onOriginalQuality: isUser ? null : () {
                                    final project = ref.read(projectControllerProvider).selectedProject;
                                    if (project?.sourceVideoPath != null && message.metadata != null) {
                                        try {
                                          final segmentsJson = message.metadata!['segments'] as List;
                                          final segments = segmentsJson.map((e) => VideoSegment.fromJson(e)).toList();
                                          
                                          ref.read(editorControllerProvider.notifier)
                                              .processOriginalQuality(File(project!.sourceVideoPath!), segments);
                                        } catch(e) {
                                           print("Error parsing segments: $e");
                                        }
                                    }
                                }
                              ),
                          ]
                      ],
                   ),
                 ),
              ],
            ),
          ),
          
          if (!isUser) const Spacer(), // Push to left if simple
        ],
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  final String videoPath;
  final VoidCallback? onOriginalQuality;

  const _VideoPreview({required this.videoPath, this.onOriginalQuality});

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  // Simple thumbnail placeholder for now or integrated player
  // Since we are iterating fast, just a button to open and a static placeholder
  
  Future<void> _openVideo() async {
    if (Platform.isWindows) {
      await Process.run('explorer', [widget.videoPath]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
        width: 320,
        decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                AspectRatio(
                    aspectRatio: 16/9,
                    child: Container(
                        decoration: const BoxDecoration(
                             color: Colors.black87,
                             borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                        ),
                        child: Center(
                            child: IconButton(
                                onPressed: _openVideo,
                                icon: const Icon(Icons.play_circle_outline, size: 48, color: Colors.white70),
                            ),
                        ),
                    ),
                ),
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                            TextButton.icon(
                                onPressed: _openVideo,
                                icon: const Icon(Icons.open_in_new, size: 16),
                                label: const Text('Open'),
                                style: TextButton.styleFrom(foregroundColor: Colors.white),
                            ),
                            if (widget.onOriginalQuality != null)
                                TextButton.icon(
                                    onPressed: widget.onOriginalQuality,
                                    icon: const Icon(Icons.high_quality, size: 16),
                                    label: const Text('Original Q.'),
                                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF6B8B)),
                                )
                        ],
                    ),
                ),
            ],
        ),
    );
  }
}

class _ProcessingBubble extends ConsumerWidget {
    final String status;
    final double progress;
    const _ProcessingBubble({required this.status, required this.progress});

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Row(
               children: [
                   Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xFFFF6B8B), Colors.purple]),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(child: SizedBox(width: 20, height: 20, 
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
                   ),
                   const SizedBox(width: 16),
                   Container(
                       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                       decoration: const BoxDecoration(
                           color: Color(0xFF233044),
                           borderRadius: BorderRadius.only(
                               topLeft: Radius.circular(16),
                               topRight: Radius.circular(16),
                               bottomRight: Radius.circular(16),
                           ),
                       ),
                       child: Column(
                           crossAxisAlignment: CrossAxisAlignment.start,
                           children: [
                               Row(
                                 mainAxisSize: MainAxisSize.min,
                                 children: [
                                   Text('$status (${(progress * 100).toInt()}%)', style: const TextStyle(color: Colors.white, fontSize: 13)),
                                   const SizedBox(width: 12),
                                   InkWell(
                                     onTap: () {
                                       ref.read(chatControllerProvider.notifier).cancelProcessing();
                                     },
                                     child: const Tooltip(
                                       message: 'Cancelar proceso',
                                       child: Icon(Icons.cancel, size: 16, color: Colors.white54),
                                     ),
                                   )
                                 ],
                               ),
                               const SizedBox(height: 8),
                               SizedBox(
                                   width: 200,
                                   child: LinearProgressIndicator(value: progress, backgroundColor: Colors.white10, color: const Color(0xFFFF6B8B)),
                               ),
                           ],
                       ),
                   ),
               ],
            ),
        );
    }
}

class _InputArea extends ConsumerStatefulWidget {
  final bool enabled;
  const _InputArea({required this.enabled});

  @override
  ConsumerState<_InputArea> createState() => _InputAreaState();
}

class _InputAreaState extends ConsumerState<_InputArea> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  File? _attachedFile;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty && _attachedFile == null) return;
    
    ref.read(chatControllerProvider.notifier).sendMessage(text, attachedVideo: _attachedFile);
    _controller.clear();
    setState(() => _attachedFile = null);
  }

  Future<void> _attachFile() async {
     final result = await FilePicker.platform.pickFiles(type: FileType.video);
     if (result != null && result.files.single.path != null) {
         final file = File(result.files.single.path!);
         setState(() {
             _attachedFile = file;
         });
         // Trigger proactive compression
         ref.read(chatControllerProvider.notifier).preCompressAttachment(file);
     }
  }

  void _removeFile() {
      ref.read(chatControllerProvider.notifier).cancelCompression();
      setState(() => _attachedFile = null);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
         color: Color(0xFF1A1F2C), // Slightly lighter bottom bar
         border: Border(top: BorderSide(color: Colors.white10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_attachedFile != null)
             Consumer(
               builder: (context, ref, child) {
                 final chatState = ref.watch(chatControllerProvider);
                 return Padding(
                     padding: const EdgeInsets.only(bottom: 12),
                     child: Container(
                         padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                         decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(8)),
                         child: Row(
                             mainAxisSize: MainAxisSize.min,
                             children: [
                                 const Icon(Icons.video_file, color: Colors.white, size: 20),
                                 const SizedBox(width: 8),
                                 Column(
                                   crossAxisAlignment: CrossAxisAlignment.start,
                                   mainAxisSize: MainAxisSize.min,
                                   children: [
                                     Text(
                                         _attachedFile!.path.split(Platform.pathSeparator).last,
                                         style: const TextStyle(color: Colors.white, fontSize: 12),
                                     ),
                                     if (chatState.isCompressingAttachment)
                                        SizedBox(
                                          width: 100,
                                          child: Padding(
                                            padding: const EdgeInsets.only(top: 4.0),
                                            child: LinearProgressIndicator(
                                              value: chatState.attachmentCompressionProgress,
                                              minHeight: 2,
                                              backgroundColor: Colors.white10,
                                              color: const Color(0xFFFF6B8B),
                                            ),
                                          ),
                                        ),
                                     if (chatState.isCompressingAttachment)
                                        const Text('Comprimiendo...', style: TextStyle(color: Colors.white54, fontSize: 10)),
                                   ],
                                 ),
                                 IconButton(
                                     icon: const Icon(Icons.close, size: 16, color: Colors.white54),
                                     onPressed: _removeFile,
                                 ),
                             ],
                         ),
                     ),
                 );
               },
             ),
          Row(
            children: [
                IconButton(
                    onPressed: widget.enabled ? _attachFile : null,
                    icon: const Icon(Icons.attach_file),
                    color: Colors.grey,
                    tooltip: 'Attach Video',
                ),
                Expanded(
                    child: Focus(
                        onKeyEvent: (node, event) {
                            if (event is KeyDownEvent && 
                                event.logicalKey == LogicalKeyboardKey.enter && 
                                !HardwareKeyboard.instance.isShiftPressed) {
                                _sendMessage();
                                return KeyEventResult.handled;
                            }
                            return KeyEventResult.ignored;
                        },
                        child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            enabled: widget.enabled,
                            maxLines: 5,
                            minLines: 1,
                            style: const TextStyle(color: Colors.white),
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.send,
                            decoration: const InputDecoration(
                                hintText: 'Describe the edit or attach a video...',
                                hintStyle: TextStyle(color: Colors.grey),
                                filled: true,
                                fillColor: Color(0xFF233044),
                                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none),
                                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                        ),
                    ),
                ),
                const SizedBox(width: 12),
                Container(
                    decoration: BoxDecoration(
                        color: const Color(0xFFFF6B8B),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                            BoxShadow(color: const Color(0xFFFF6B8B).withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4)),
                        ]
                    ),
                    child: IconButton(
                        onPressed: widget.enabled ? _sendMessage : null,
                        icon: const Icon(Icons.send_rounded),
                        color: Colors.white,
                    ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Center(child: Text('AI can make mistakes. Please review generated clips.', style: TextStyle(color: Colors.grey, fontSize: 10))),
        ],
      ),
    );
  }
}
