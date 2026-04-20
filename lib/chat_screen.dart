import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'cloudinary_upload_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
  });

  final String otherUserId;
  final String otherUserName;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController messageController = TextEditingController();
  final currentUser = FirebaseAuth.instance.currentUser;
  bool isUploadingAttachment = false;

  String get chatId {
    final ids = [currentUser!.uid, widget.otherUserId]..sort();
    return ids.join('_');
  }

  DocumentReference<Map<String, dynamic>> get chatRef =>
      FirebaseFirestore.instance.collection('chats').doc(chatId);

  Stream<QuerySnapshot<Map<String, dynamic>>> getMessages() {
    return chatRef.collection('messages').orderBy('timestamp').snapshots();
  }

  Future<void> markChatSeen() async {
    if (currentUser == null) {
      return;
    }

    await chatRef.set({
      'users': [currentUser!.uid, widget.otherUserId],
      'lastReadAt': {currentUser!.uid: FieldValue.serverTimestamp()},
    }, SetOptions(merge: true));
  }

  Future<void> sendTextMessage() async {
    final text = messageController.text.trim();
    if (text.isEmpty || currentUser == null) {
      return;
    }

    await chatRef.set({
      'users': [currentUser!.uid, widget.otherUserId],
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessageSenderId': currentUser!.uid,
      'lastMessagePreview': text,
      'lastMessageType': 'text',
      'lastReadAt': {currentUser!.uid: FieldValue.serverTimestamp()},
    }, SetOptions(merge: true));

    await chatRef.collection('messages').add({
      'message': text,
      'senderId': currentUser!.uid,
      'timestamp': FieldValue.serverTimestamp(),
      'messageType': 'text',
    });

    messageController.clear();
  }

  Future<void> sendAttachment() async {
    if (currentUser == null) {
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );

    if (result == null || result.files.single.path == null) {
      return;
    }

    setState(() {
      isUploadingAttachment = true;
    });

    try {
      final file = File(result.files.single.path!);
      final fileName = result.files.single.name;
      final extension = fileName.split('.').last.toLowerCase();
      final fileUrl = await CloudinaryUploadService.uploadFile(
        file,
        fileName: fileName,
        folder: 'gymate_chat_attachments',
      );

      await chatRef.set({
        'users': [currentUser!.uid, widget.otherUserId],
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessageSenderId': currentUser!.uid,
        'lastMessagePreview': 'Attachment: $fileName',
        'lastMessageType': 'attachment',
        'lastReadAt': {currentUser!.uid: FieldValue.serverTimestamp()},
      }, SetOptions(merge: true));

      await chatRef.collection('messages').add({
        'message': fileName,
        'senderId': currentUser!.uid,
        'timestamp': FieldValue.serverTimestamp(),
        'messageType': 'attachment',
        'fileName': fileName,
        'fileType': extension,
        'fileUrl': fileUrl,
      });

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Attachment sent')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Attachment failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploadingAttachment = false;
        });
      }
    }
  }

  Future<void> openFile(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invalid attachment URL')));
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open attachment')),
      );
    }
  }

  bool isImageType(String? fileType) {
    return const {
      'jpg',
      'jpeg',
      'png',
      'webp',
    }.contains(fileType?.toLowerCase());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      markChatSeen();
    });
  }

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.otherUserName)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: getMessages(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data?.docs ?? [];

                if (messages.isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    markChatSeen();
                  });
                }

                if (messages.isEmpty) {
                  return const Center(child: Text('Start the conversation'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final data = messages[index].data();
                    final isMine = data['senderId'] == currentUser?.uid;
                    final message = data['message'] as String? ?? '';
                    final messageType =
                        data['messageType'] as String? ?? 'text';
                    final fileUrl = data['fileUrl'] as String?;
                    final fileType = data['fileType'] as String?;

                    return Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        width: MediaQuery.of(context).size.width * 0.72,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isMine
                              ? Theme.of(context).colorScheme.primary
                              : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: messageType == 'attachment'
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (isImageType(fileType) &&
                                      fileUrl != null &&
                                      fileUrl.isNotEmpty)
                                    GestureDetector(
                                      onTap: () => openFile(context, fileUrl),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: Image.network(
                                          fileUrl,
                                          height: 160,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            height: 120,
                                            color: Colors.black12,
                                            alignment: Alignment.center,
                                            child: const Icon(
                                              Icons.broken_image_outlined,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Row(
                                    children: [
                                      Icon(
                                        isImageType(fileType)
                                            ? Icons.image_outlined
                                            : Icons.picture_as_pdf_outlined,
                                        color: isMine
                                            ? Colors.white70
                                            : Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          message,
                                          style: TextStyle(
                                            color: isMine
                                                ? Colors.white
                                                : Colors.black87,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed:
                                        fileUrl == null || fileUrl.isEmpty
                                        ? null
                                        : () => openFile(context, fileUrl),
                                    child: Text(
                                      'Open attachment',
                                      style: TextStyle(
                                        color: isMine
                                            ? Colors.white
                                            : Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                message,
                                style: TextStyle(
                                  color: isMine ? Colors.white : Colors.black87,
                                ),
                              ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton(
                    onPressed: isUploadingAttachment ? null : sendAttachment,
                    icon: isUploadingAttachment
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.attach_file_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Type your message',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: sendTextMessage,
                    child: const Text('Send'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
