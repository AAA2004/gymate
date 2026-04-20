import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'badge_icon.dart';
import 'chat_screen.dart';
import 'client_details_screen.dart';
import 'coach_profile_screen.dart';
import 'login_screen.dart';

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final user = FirebaseAuth.instance.currentUser;
  int currentIndex = 0;
  final Set<String> processingRequestIds = <String>{};

  @override
  void initState() {
    super.initState();
    expireOldSubscriptions();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> getProfile() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getUsers() {
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'user')
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getRequests() {
    return FirebaseFirestore.instance
        .collection('service_requests')
        .where('expertId', isEqualTo: user!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getReports() {
    return FirebaseFirestore.instance
        .collectionGroup('reports')
        .where('expertId', isEqualTo: user!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getMyChats() {
    return FirebaseFirestore.instance
        .collection('chats')
        .where('users', arrayContains: user!.uid)
        .snapshots();
  }

  Future<void> refreshClientCount() async {
    final now = DateTime.now();
    final acceptedRequests = await FirebaseFirestore.instance
        .collection('service_requests')
        .where('expertId', isEqualTo: user!.uid)
        .where('status', isEqualTo: 'accepted')
        .get();
    final activeCount = acceptedRequests.docs.where((doc) {
      final endsAt = doc.data()['subscriptionEndsAt'] as Timestamp?;
      return endsAt == null || endsAt.toDate().isAfter(now);
    }).length;

    await FirebaseFirestore.instance.collection('users').doc(user!.uid).set({
      'clientCount': activeCount,
    }, SetOptions(merge: true));
  }

  Future<void> expireOldSubscriptions() async {
    if (user == null) {
      return;
    }

    final now = DateTime.now();
    final snapshot = await FirebaseFirestore.instance
        .collection('service_requests')
        .where('expertId', isEqualTo: user!.uid)
        .get();

    final expiredDocs = snapshot.docs.where((doc) {
      final data = doc.data();
      final status = data['status'] as String? ?? '';
      final endsAt = data['subscriptionEndsAt'] as Timestamp?;
      return status == 'accepted' &&
          endsAt != null &&
          endsAt.toDate().isBefore(now);
    }).toList();

    if (expiredDocs.isEmpty) {
      await refreshClientCount();
      return;
    }

    final batch = FirebaseFirestore.instance.batch();

    for (final doc in expiredDocs) {
      final data = doc.data();
      final clientId = data['userId'] as String?;
      if (clientId == null || clientId.isEmpty) {
        continue;
      }
      final clientRef = FirebaseFirestore.instance
          .collection('users')
          .doc(clientId);
      final clientSnapshot = await clientRef.get();
      final selectedCoachId =
          clientSnapshot.data()?['selectedCoachId'] as String?;

      batch.set(doc.reference, {
        'status': 'expired',
        'expiredAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      batch.set(clientRef, {
        'assignedExpertIds': FieldValue.arrayRemove([user!.uid]),
        if (selectedCoachId == user!.uid)
          'selectedCoachId': FieldValue.delete(),
      }, SetOptions(merge: true));
    }

    await batch.commit();
    await refreshClientCount();
  }

  Future<void> updateRequestStatus({
    required BuildContext context,
    required String requestId,
    required String status,
    required String clientId,
  }) async {
    setState(() {
      processingRequestIds.add(requestId);
    });

    try {
      final batch = FirebaseFirestore.instance.batch();
      final requestRef = FirebaseFirestore.instance
          .collection('service_requests')
          .doc(requestId);
      final clientRef = FirebaseFirestore.instance
          .collection('users')
          .doc(clientId);

      batch.set(requestRef, {
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (status == 'accepted') {
        final subscriptionEndsAt = Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 30)),
        );
        batch.set(clientRef, {
          'assignedExpertIds': FieldValue.arrayUnion([user!.uid]),
          'selectedCoachId': user!.uid,
        }, SetOptions(merge: true));
        batch.set(requestRef, {
          'acceptedAt': FieldValue.serverTimestamp(),
          'subscriptionEndsAt': subscriptionEndsAt,
          'expiredAt': FieldValue.delete(),
        }, SetOptions(merge: true));
      } else {
        final clientSnapshot = await clientRef.get();
        final clientData = clientSnapshot.data() ?? {};
        final selectedCoachId = clientData['selectedCoachId'] as String?;

        batch.set(clientRef, {
          'assignedExpertIds': FieldValue.arrayRemove([user!.uid]),
          if (selectedCoachId == user!.uid)
            'selectedCoachId': FieldValue.delete(),
        }, SetOptions(merge: true));
      }

      await batch.commit();
      await refreshClientCount();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'accepted'
                  ? 'Client accepted successfully'
                  : 'Client request rejected',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not update request: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          processingRequestIds.remove(requestId);
        });
      }
    }
  }

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) {
      return;
    }

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> markNotificationsSeen() async {
    await FirebaseFirestore.instance.collection('users').doc(user!.uid).set({
      'coachNotificationSeenAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> showChangePasswordDialog() async {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Change Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current Password',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newPasswordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Update'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || user?.email == null) {
      currentPasswordController.dispose();
      newPasswordController.dispose();
      return;
    }

    try {
      final credential = EmailAuthProvider.credential(
        email: user!.email!,
        password: currentPasswordController.text.trim(),
      );
      await user!.reauthenticateWithCredential(credential);
      await user!.updatePassword(newPasswordController.text.trim());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password updated successfully')),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Could not update password')),
        );
      }
    } finally {
      currentPasswordController.dispose();
      newPasswordController.dispose();
    }
  }

  Future<void> openPaymentProof(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid payment screenshot URL')),
      );
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open payment screenshot')),
      );
    }
  }

  Set<String> unreadChatPartnerIds(
    QuerySnapshot<Map<String, dynamic>> chatSnapshot,
  ) {
    final partnerIds = <String>{};

    for (final doc in chatSnapshot.docs) {
      final data = doc.data();
      final updatedAt = data['updatedAt'] as Timestamp?;
      final lastMessageSenderId = data['lastMessageSenderId'] as String?;
      final lastReadAt = (data['lastReadAt'] as Map<String, dynamic>?) ?? {};
      final currentUserReadAt = lastReadAt[user!.uid] as Timestamp?;
      final users = List<String>.from(data['users'] as List? ?? []);

      if (lastMessageSenderId == null ||
          lastMessageSenderId == user!.uid ||
          updatedAt == null) {
        continue;
      }

      final unread =
          currentUserReadAt == null ||
          currentUserReadAt.millisecondsSinceEpoch <
              updatedAt.millisecondsSinceEpoch;

      if (unread) {
        final partnerId = users.firstWhere(
          (id) => id != user!.uid,
          orElse: () => '',
        );
        if (partnerId.isNotEmpty) {
          partnerIds.add(partnerId);
        }
      }
    }

    return partnerIds;
  }

  bool hasUnreadNotifications(
    Map<String, dynamic> profileData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> requestDocs,
  ) {
    final seenAt = profileData['coachNotificationSeenAt'] as Timestamp?;

    for (final doc in requestDocs) {
      final data = doc.data();
      final updatedAt =
          (data['updatedAt'] as Timestamp?) ??
          (data['createdAt'] as Timestamp?);
      if (updatedAt != null &&
          (seenAt == null ||
              updatedAt.millisecondsSinceEpoch >
                  seenAt.millisecondsSinceEpoch)) {
        return true;
      }
    }

    return false;
  }

  Widget buildHero(BuildContext context, Map<String, dynamic> profileData) {
    final name = (profileData['name'] as String?)?.trim();
    final expertiseType = (profileData['expertiseType'] as String?) ?? 'Coach';
    final monthlyPrice = (profileData['monthlyPrice'] as num?)?.toDouble() ?? 0;
    final profileImageUrl = (profileData['profileImageUrl'] as String?)?.trim();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0C0C0C), Color(0xFF151515), Color(0xFF231F19)],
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
            radius: 32,
            backgroundColor: const Color(0xFFD4AF6A).withValues(alpha: 0.16),
            backgroundImage:
                profileImageUrl != null && profileImageUrl.isNotEmpty
                ? NetworkImage(profileImageUrl)
                : null,
            child: profileImageUrl == null || profileImageUrl.isEmpty
                ? const Icon(
                    Icons.person_rounded,
                    size: 28,
                    color: Color(0xFFD4AF6A),
                  )
                : null,
          ),
          const SizedBox(height: 16),
          Text(
            name?.isNotEmpty == true ? name! : 'Expert Home',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 10),
          Text(
            '$expertiseType • \$${monthlyPrice.toStringAsFixed(0)} / month',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget buildHomeTab(
    BuildContext context,
    DocumentSnapshot<Map<String, dynamic>> profileDoc,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> users,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> requestDocs,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> reports,
    Set<String> unreadChatPartners,
  ) {
    final profileData = profileDoc.data() ?? {};
    final now = DateTime.now();
    final reportBuckets =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    final activeClientIds = requestDocs
        .where((doc) {
          final data = doc.data();
          final status = data['status'] as String? ?? '';
          final endsAt = data['subscriptionEndsAt'] as Timestamp?;
          return status == 'accepted' &&
              (endsAt == null || endsAt.toDate().isAfter(now));
        })
        .map((doc) => doc.data()['userId'] as String?)
        .whereType<String>()
        .toSet();
    final assignedUsers = users
        .where((client) => activeClientIds.contains(client.id))
        .toList();

    for (final report in reports) {
      final clientId = (report.data()['uploadedById'] as String?) ?? 'unknown';
      reportBuckets.putIfAbsent(clientId, () => []).add(report);
    }

    return ListView(
      key: const ValueKey('coach-home'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        buildHero(context, profileData),
        const SizedBox(height: 20),
        Text('Your clients', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (assignedUsers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No clients assigned yet.'),
            ),
          ),
        ...assignedUsers.map((client) {
          final data = client.data();
          final name = (data['name'] as String?)?.trim();
          final email = (data['email'] as String?)?.trim() ?? 'Client';
          final displayName = name != null && name.isNotEmpty ? name : email;
          final profileImageUrl = (data['profileImageUrl'] as String?)?.trim();
          final clientReports = reportBuckets[client.id] ?? [];
          final hasUnreadChat = unreadChatPartners.contains(client.id);

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ClientDetailsScreen(
                        clientId: client.id,
                        clientName: displayName,
                        clientEmail: email,
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: const Color(
                              0xFFD4AF6A,
                            ).withValues(alpha: 0.14),
                            backgroundImage:
                                profileImageUrl != null &&
                                    profileImageUrl.isNotEmpty
                                ? NetworkImage(profileImageUrl)
                                : null,
                            child:
                                profileImageUrl == null ||
                                    profileImageUrl.isEmpty
                                ? const Icon(
                                    Icons.person_rounded,
                                    color: Color(0xFFD4AF6A),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(email),
                                const SizedBox(height: 6),
                                Text(
                                  'Reports uploaded: ${clientReports.length}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    otherUserId: client.id,
                                    otherUserName: displayName,
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                BadgeIcon(
                                  icon: Icons.chat_bubble_outline_rounded,
                                  showDot: hasUnreadChat,
                                  iconColor: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                const Text('Chat'),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tap to open full client info',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget buildNotificationsTab(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> requestDocs,
  ) {
    final pendingRequests =
        requestDocs
            .where((doc) => (doc.data()['status'] as String?) == 'pending')
            .toList()
          ..sort((a, b) {
            final tsA =
                (a.data()['updatedAt'] as Timestamp?) ??
                (a.data()['createdAt'] as Timestamp?);
            final tsB =
                (b.data()['updatedAt'] as Timestamp?) ??
                (b.data()['createdAt'] as Timestamp?);
            return (tsB?.millisecondsSinceEpoch ?? 0).compareTo(
              tsA?.millisecondsSinceEpoch ?? 0,
            );
          });

    return ListView(
      key: const ValueKey('coach-notifications'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF151515),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: const Color(0xFFD4AF6A).withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Client requests',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Approve or reject new clients from here.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (pendingRequests.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No pending requests.'),
            ),
          ),
        ...pendingRequests.map((request) {
          final data = request.data();
          final clientName = (data['userName'] as String?) ?? 'Client';
          final clientEmail = (data['userEmail'] as String?) ?? '';
          final paymentProofUrl = (data['paymentProofUrl'] as String?)?.trim();
          final bankAccountUsername =
              (data['bankAccountUsername'] as String?)?.trim() ?? '';
          final monthlyPrice = (data['monthlyPrice'] as num?)?.toDouble();
          final isProcessing = processingRequestIds.contains(request.id);

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      clientName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(clientEmail),
                    if (monthlyPrice != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Monthly payment: \$${monthlyPrice.toStringAsFixed(0)}',
                      ),
                    ],
                    if (bankAccountUsername.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Sent to: $bankAccountUsername'),
                    ],
                    const SizedBox(height: 12),
                    if (paymentProofUrl != null && paymentProofUrl.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () =>
                            openPaymentProof(context, paymentProofUrl),
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: const Text('Open Payment Screenshot'),
                      )
                    else
                      Text(
                        'No payment screenshot uploaded yet.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed:
                                isProcessing ||
                                    paymentProofUrl == null ||
                                    paymentProofUrl.isEmpty
                                ? null
                                : () => updateRequestStatus(
                                    context: context,
                                    requestId: request.id,
                                    status: 'accepted',
                                    clientId: data['userId'] as String,
                                  ),
                            child: Text(isProcessing ? 'Working...' : 'Accept'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isProcessing
                                ? null
                                : () => updateRequestStatus(
                                    context: context,
                                    requestId: request.id,
                                    status: 'rejected',
                                    clientId: data['userId'] as String,
                                  ),
                            child: const Text('Reject'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget buildSettingsTab(
    BuildContext context,
    DocumentSnapshot<Map<String, dynamic>> profileDoc,
  ) {
    final data = profileDoc.data() ?? {};
    final name = (data['name'] as String?)?.trim().isNotEmpty == true
        ? data['name'] as String
        : (data['email'] as String? ?? 'Expert');
    final expertiseType = (data['expertiseType'] as String?) ?? 'Coach';
    final bio = (data['bio'] as String?)?.trim();
    final monthlyPrice = (data['monthlyPrice'] as num?)?.toDouble() ?? 0;
    final profileImageUrl = (data['profileImageUrl'] as String?)?.trim();

    return ListView(
      key: const ValueKey('coach-settings'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF151515),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: const Color(0xFFD4AF6A).withValues(alpha: 0.08),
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
                    profileImageUrl != null && profileImageUrl.isNotEmpty
                    ? NetworkImage(profileImageUrl)
                    : null,
                child: profileImageUrl == null || profileImageUrl.isEmpty
                    ? const Icon(
                        Icons.person_rounded,
                        size: 30,
                        color: Color(0xFFD4AF6A),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Text(name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 10),
              Text(
                '$expertiseType • \$${monthlyPrice.toStringAsFixed(0)} / month',
              ),
              const SizedBox(height: 12),
              Text(
                bio?.isNotEmpty == true
                    ? bio!
                    : 'Add your profile details to help clients trust your service.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CoachProfileScreen()),
            );
          },
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Edit Profile'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: showChangePasswordDialog,
          icon: const Icon(Icons.lock_reset_rounded),
          label: const Text('Change Password'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => logout(context),
          icon: const Icon(Icons.logout),
          label: const Text('Logout'),
        ),
      ],
    );
  }

  Widget buildQueryWarning(BuildContext context, String message) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: getProfile(),
      builder: (context, profileSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: getUsers(),
          builder: (context, assignedSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: getRequests(),
              builder: (context, requestSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: getReports(),
                  builder: (context, reportSnapshot) {
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: getMyChats(),
                      builder: (context, chatSnapshot) {
                        if (profileSnapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Scaffold(
                            body: Center(child: CircularProgressIndicator()),
                          );
                        }

                        final profile = profileSnapshot.data;
                        if (profile == null) {
                          return const Scaffold(
                            body: Center(
                              child: Text('Unable to load coach screen'),
                            ),
                          );
                        }

                        final profileData = profile.data() ?? {};
                        final assignedUsers = assignedSnapshot.data?.docs ?? [];
                        final requests = requestSnapshot.data?.docs ?? [];
                        final reports = reportSnapshot.data?.docs ?? [];
                        final chats = chatSnapshot.data;
                        final warnings = <String>[];

                        if (assignedSnapshot.hasError) {
                          warnings.add(
                            'Assigned clients could not be loaded yet. This is often a Firestore index/setup issue.',
                          );
                        }
                        if (requestSnapshot.hasError) {
                          warnings.add(
                            'Client requests could not be loaded yet. Check Firestore indexes if needed.',
                          );
                        }
                        if (reportSnapshot.hasError) {
                          warnings.add(
                            'Reports could not be loaded yet. Check Firestore indexes if needed.',
                          );
                        }

                        final unreadChatPartners = chats == null
                            ? <String>{}
                            : unreadChatPartnerIds(chats);
                        final notificationDot = hasUnreadNotifications(
                          profileData,
                          requests,
                        );

                        final pages = [
                          buildHomeTab(
                            context,
                            profile,
                            assignedUsers,
                            requests,
                            reports,
                            unreadChatPartners,
                          ),
                          buildNotificationsTab(context, requests),
                          buildSettingsTab(context, profile),
                        ];

                        return Scaffold(
                          body: Column(
                            children: [
                              for (final warning in warnings)
                                buildQueryWarning(context, warning),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 250),
                                  child: pages[currentIndex],
                                ),
                              ),
                            ],
                          ),
                          bottomNavigationBar: BottomNavigationBar(
                            currentIndex: currentIndex,
                            onTap: (value) {
                              if (value == 1) {
                                markNotificationsSeen();
                              }
                              setState(() {
                                currentIndex = value;
                              });
                            },
                            items: [
                              BottomNavigationBarItem(
                                icon: BadgeIcon(
                                  icon: Icons.home_rounded,
                                  showDot: unreadChatPartners.isNotEmpty,
                                ),
                                label: 'Home',
                              ),
                              BottomNavigationBarItem(
                                icon: BadgeIcon(
                                  icon: Icons.notifications_rounded,
                                  showDot: notificationDot,
                                ),
                                label: 'Notifications',
                              ),
                              const BottomNavigationBarItem(
                                icon: Icon(Icons.settings_rounded),
                                label: 'Settings',
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
