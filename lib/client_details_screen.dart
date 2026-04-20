import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'chat_screen.dart';

class ClientDetailsScreen extends StatelessWidget {
  const ClientDetailsScreen({
    super.key,
    required this.clientId,
    required this.clientName,
    required this.clientEmail,
  });

  final String clientId;
  final String clientName;
  final String clientEmail;

  Stream<DocumentSnapshot<Map<String, dynamic>>> getClient() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(clientId)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getReports() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(clientId)
        .collection('reports')
        .orderBy('uploadedAt', descending: true)
        .snapshots();
  }

  Future<void> openReport(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invalid report URL')));
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this report')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(clientName)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: getClient(),
        builder: (context, clientSnapshot) {
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: getReports(),
            builder: (context, reportSnapshot) {
              if (clientSnapshot.connectionState == ConnectionState.waiting ||
                  reportSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final clientData = clientSnapshot.data?.data() ?? {};
              final reports = reportSnapshot.data?.docs ?? [];
              final name = (clientData['name'] as String?)?.trim();
              final bio = (clientData['bio'] as String?)?.trim();
              final profileImageUrl = (clientData['profileImageUrl'] as String?)
                  ?.trim();

              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF0D0D0D),
                          Color(0xFF161616),
                          Color(0xFF262018),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: const Color(0xFFD4AF6A).withValues(alpha: 0.14),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: const Color(
                            0xFFD4AF6A,
                          ).withValues(alpha: 0.16),
                          backgroundImage:
                              profileImageUrl != null &&
                                  profileImageUrl.isNotEmpty
                              ? NetworkImage(profileImageUrl)
                              : null,
                          child:
                              profileImageUrl == null || profileImageUrl.isEmpty
                              ? const Icon(
                                  Icons.person_rounded,
                                  size: 28,
                                  color: Color(0xFFD4AF6A),
                                )
                              : null,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          name != null && name.isNotEmpty ? name : clientName,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          clientEmail,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          bio != null && bio.isNotEmpty
                              ? bio
                              : 'No extra client notes available.',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            otherUserId: clientId,
                            otherUserName: name != null && name.isNotEmpty
                                ? name
                                : clientName,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Open Chat'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Uploaded Reports',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  if (reports.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          'This client has not uploaded reports yet.',
                        ),
                      ),
                    ),
                  ...reports.map((report) {
                    final data = report.data();
                    final fileName =
                        (data['fileName'] as String?)?.trim() ?? 'Report';
                    final expertName =
                        (data['expertName'] as String?)?.trim() ?? 'Expert';
                    final fileUrl = (data['fileUrl'] as String?)?.trim();
                    final uploadedAt = data['uploadedAt'] as Timestamp?;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.insert_drive_file_rounded),
                          title: Text(fileName),
                          subtitle: Text(
                            uploadedAt == null
                                ? 'Shared with $expertName'
                                : 'Shared with $expertName on ${uploadedAt.toDate().day}/${uploadedAt.toDate().month}/${uploadedAt.toDate().year}',
                          ),
                          trailing: TextButton(
                            onPressed: fileUrl == null || fileUrl.isEmpty
                                ? null
                                : () => openReport(context, fileUrl),
                            child: const Text('Open'),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
