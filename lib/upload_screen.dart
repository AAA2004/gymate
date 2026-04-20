import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'cloudinary_upload_service.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final currentUser = FirebaseAuth.instance.currentUser;
  bool isUploading = false;
  String? selectedExpertId;

  Stream<DocumentSnapshot<Map<String, dynamic>>> getUserDoc() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getExperts() {
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'coach')
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getReports() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser!.uid)
        .collection('reports')
        .orderBy('uploadedAt', descending: true)
        .snapshots();
  }

  String expertName(Map<String, dynamic> data) {
    final name = (data['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    return (data['email'] as String?)?.trim() ?? 'Expert';
  }

  Future<void> openFile(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invalid file URL')));
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open this file')));
    }
  }

  Future<void> removeReport(BuildContext context, String reportId) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser!.uid)
        .collection('reports')
        .doc(reportId)
        .delete();

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Report removed')));
  }

  Future<void> uploadFile() async {
    if (selectedExpertId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose an assigned expert first')),
      );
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
      isUploading = true;
    });

    try {
      final expertDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(selectedExpertId)
          .get();
      final expertData = expertDoc.data() ?? {};
      final expertDisplayName = expertName(expertData);

      final file = File(result.files.single.path!);
      final fileName = result.files.single.name;
      final extension = fileName.split('.').last.toLowerCase();
      final downloadUrl = await CloudinaryUploadService.uploadFile(
        file,
        fileName: fileName,
        folder: 'gymate_reports',
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser!.uid)
          .collection('reports')
          .add({
            'fileName': fileName,
            'fileUrl': downloadUrl,
            'fileType': extension,
            'expertId': selectedExpertId,
            'expertName': expertDisplayName,
            'uploadedAt': FieldValue.serverTimestamp(),
            'uploadedById': currentUser!.uid,
            'uploadedByEmail': currentUser!.email,
          });

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report uploaded successfully')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: getUserDoc(),
      builder: (context, userSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: getExperts(),
          builder: (context, expertSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting ||
                expertSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final userData = userSnapshot.data?.data() ?? {};
            final assignedIds = List<String>.from(
              userData['assignedExpertIds'] as List? ?? [],
            );
            final assignedExperts =
                expertSnapshot.data?.docs
                    .where((expert) => assignedIds.contains(expert.id))
                    .toList() ??
                [];

            if (selectedExpertId == null && assignedExperts.isNotEmpty) {
              selectedExpertId = assignedExperts.first.id;
            }

            return Scaffold(
              appBar: AppBar(title: const Text('Upload InBody')),
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (assignedExperts.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                            'You need an accepted coach or nutrition expert assignment before uploading reports.',
                          ),
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: selectedExpertId,
                        decoration: const InputDecoration(
                          labelText: 'Send report to',
                        ),
                        items: assignedExperts.map((expert) {
                          return DropdownMenuItem(
                            value: expert.id,
                            child: Text(expertName(expert.data())),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedExpertId = value;
                          });
                        },
                      ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: isUploading || assignedExperts.isEmpty
                          ? null
                          : uploadFile,
                      icon: const Icon(Icons.upload_file_rounded),
                      label: Text(
                        isUploading ? 'Uploading...' : 'Upload Image or PDF',
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Your uploaded reports',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: getReports(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          if (!snapshot.hasData ||
                              snapshot.data!.docs.isEmpty) {
                            return const Center(
                              child: Text('No reports uploaded yet'),
                            );
                          }

                          return ListView.builder(
                            itemCount: snapshot.data!.docs.length,
                            itemBuilder: (context, index) {
                              final doc = snapshot.data!.docs[index];
                              final data = doc.data();
                              final fileName =
                                  (data['fileName'] as String?)?.trim() ??
                                  'Report';
                              final expertNameText =
                                  (data['expertName'] as String?)?.trim() ??
                                  'Assigned expert';
                              final fileUrl =
                                  (data['fileUrl'] as String?)?.trim() ?? '';

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.insert_drive_file_rounded,
                                      ),
                                      title: Text(fileName),
                                      subtitle: Text(
                                        'Shared with $expertNameText',
                                      ),
                                      trailing: Wrap(
                                        spacing: 4,
                                        children: [
                                          TextButton(
                                            onPressed: fileUrl.isEmpty
                                                ? null
                                                : () => openFile(
                                                    context,
                                                    fileUrl,
                                                  ),
                                            child: const Text('View'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                removeReport(context, doc.id),
                                            child: const Text('Remove'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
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
          },
        );
      },
    );
  }
}
