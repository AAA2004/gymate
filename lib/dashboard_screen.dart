import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:io';

import 'badge_icon.dart';
import 'chat_screen.dart';
import 'cloudinary_upload_service.dart';
import 'coach_details_screen.dart';
import 'login_screen.dart';
import 'payment_request_screen.dart';
import 'upload_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final user = FirebaseAuth.instance.currentUser;
  final searchController = TextEditingController();
  int currentIndex = 0;
  String serviceFilter = 'All';
  String sortFilter = 'Most Popular';
  bool isUploadingProfilePhoto = false;

  @override
  void initState() {
    super.initState();
    expireOldSubscriptions();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getExperts() {
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'coach')
        .snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> getCurrentUser() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getMyRequests() {
    return FirebaseFirestore.instance
        .collection('service_requests')
        .where('userId', isEqualTo: user!.uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getMyChats() {
    return FirebaseFirestore.instance
        .collection('chats')
        .where('users', arrayContains: user!.uid)
        .snapshots();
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
      'notificationSeenAt': FieldValue.serverTimestamp(),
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

  Future<void> uploadProfilePhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png'],
    );

    if (result == null || result.files.single.path == null) {
      return;
    }

    setState(() {
      isUploadingProfilePhoto = true;
    });

    try {
      final file = File(result.files.single.path!);
      final imageUrl = await CloudinaryUploadService.uploadFile(
        file,
        fileName: result.files.single.name,
        folder: 'gymate_profile_photos',
      );

      await FirebaseFirestore.instance.collection('users').doc(user!.uid).set({
        'profileImageUrl': imageUrl,
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile photo updated')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Photo upload failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploadingProfilePhoto = false;
        });
      }
    }
  }

  Future<void> expireOldSubscriptions() async {
    if (user == null) {
      return;
    }

    final now = DateTime.now();
    final snapshot = await FirebaseFirestore.instance
        .collection('service_requests')
        .where('userId', isEqualTo: user!.uid)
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
      return;
    }

    final batch = FirebaseFirestore.instance.batch();
    final userRef = FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid);

    for (final doc in expiredDocs) {
      final expertId = doc.data()['expertId'] as String?;
      batch.set(doc.reference, {
        'status': 'expired',
        'expiredAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (expertId != null && expertId.isNotEmpty) {
        batch.set(userRef, {
          'assignedExpertIds': FieldValue.arrayRemove([expertId]),
        }, SetOptions(merge: true));
      }
    }

    await batch.commit();
  }

  String expertName(Map<String, dynamic> data) {
    final name = (data['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    return (data['email'] as String?)?.trim() ?? 'Expert';
  }

  Future<void> sendAssignmentRequest({
    required BuildContext context,
    required String expertId,
    required String expertName,
    required String expertiseType,
    required double monthlyPrice,
    required String bankAccountUsername,
    required bool isAssigned,
    required bool hasPending,
  }) async {
    if (isAssigned || hasPending) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentRequestScreen(
          expertId: expertId,
          expertName: expertName,
          expertiseType: expertiseType,
          monthlyPrice: monthlyPrice,
          bankAccountUsername: bankAccountUsername,
        ),
      ),
    );
  }

  Future<void> rateExpert({
    required BuildContext context,
    required String expertId,
    required String expertName,
  }) async {
    double selectedRating = 5;

    final rating = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text('Rate $expertName'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Slider(
                    value: selectedRating,
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: selectedRating.toStringAsFixed(0),
                    onChanged: (value) {
                      setDialogState(() {
                        selectedRating = value;
                      });
                    },
                  ),
                  Text('${selectedRating.toStringAsFixed(0)} / 5'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(dialogContext, selectedRating),
                  child: const Text('Submit'),
                ),
              ],
            );
          },
        );
      },
    );

    if (rating == null) {
      return;
    }

    final expertRef = FirebaseFirestore.instance
        .collection('users')
        .doc(expertId);
    await expertRef.collection('ratings').doc(user!.uid).set({
      'userId': user!.uid,
      'rating': rating,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final ratingsSnapshot = await expertRef.collection('ratings').get();
    final ratings = ratingsSnapshot.docs
        .map((doc) => (doc.data()['rating'] as num?)?.toDouble() ?? 0)
        .where((value) => value > 0)
        .toList();
    final average = ratings.isEmpty
        ? 0.0
        : ratings.reduce((a, b) => a + b) / ratings.length;

    await expertRef.set({
      'averageRating': average,
      'ratingCount': ratings.length,
    }, SetOptions(merge: true));

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Rating submitted')));
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> sortExperts(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> experts,
  ) {
    final filtered = experts.where((expert) {
      final data = expert.data();
      final name = expertName(data).toLowerCase();
      final type = (data['expertiseType'] as String?) ?? 'Coach';
      final search = searchController.text.trim().toLowerCase();

      final matchesSearch =
          search.isEmpty ||
          name.contains(search) ||
          ((data['bio'] as String?)?.toLowerCase().contains(search) ?? false);
      final matchesType = serviceFilter == 'All' || type == serviceFilter;

      return matchesSearch && matchesType;
    }).toList();

    filtered.sort((a, b) {
      final dataA = a.data();
      final dataB = b.data();

      if (sortFilter == 'Ratings') {
        final ratingA = (dataA['averageRating'] as num?)?.toDouble() ?? 0;
        final ratingB = (dataB['averageRating'] as num?)?.toDouble() ?? 0;
        return ratingB.compareTo(ratingA);
      }

      final clientsA = (dataA['clientCount'] as num?)?.toInt() ?? 0;
      final clientsB = (dataB['clientCount'] as num?)?.toInt() ?? 0;
      return clientsB.compareTo(clientsA);
    });

    return filtered;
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
    Map<String, dynamic> userData,
    QuerySnapshot<Map<String, dynamic>> requestSnapshot,
  ) {
    final seenAt = userData['notificationSeenAt'] as Timestamp?;
    for (final doc in requestSnapshot.docs) {
      final data = doc.data();
      final status = (data['status'] as String?) ?? 'pending';
      final updatedAt =
          (data['updatedAt'] as Timestamp?) ??
          (data['createdAt'] as Timestamp?);
      if (status != 'pending' &&
          updatedAt != null &&
          (seenAt == null ||
              updatedAt.millisecondsSinceEpoch >
                  seenAt.millisecondsSinceEpoch)) {
        return true;
      }
    }
    return false;
  }

  Widget buildHero(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0D0D0D), Color(0xFF171717), Color(0xFF25201A)],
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
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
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
    DocumentSnapshot<Map<String, dynamic>> userDoc,
    QuerySnapshot<Map<String, dynamic>> expertSnapshot,
    QuerySnapshot<Map<String, dynamic>> requestSnapshot,
    Set<String> unreadChatPartners,
  ) {
    final now = DateTime.now();
    final activeRequests = requestSnapshot.docs.where((doc) {
      final data = doc.data();
      final status = data['status'] as String? ?? '';
      final endsAt = data['subscriptionEndsAt'] as Timestamp?;
      return status == 'accepted' &&
          (endsAt == null || endsAt.toDate().isAfter(now));
    }).toList();
    final assignedIds = activeRequests
        .map((doc) => doc.data()['expertId'] as String?)
        .whereType<String>()
        .toSet();
    final requests = {
      for (final doc in requestSnapshot.docs)
        doc.data()['expertId'] as String:
            (doc.data()['status'] as String?) ?? '',
    };
    final experts = sortExperts(expertSnapshot.docs);
    final activeExperts = expertSnapshot.docs
        .where((expert) => assignedIds.contains(expert.id))
        .toList();

    return ListView(
      key: const ValueKey('user-home'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        buildHero(
          context,
          title: 'Build your support team',
          subtitle:
              'Assign multiple coaches and nutrition experts, compare prices, and keep all your progress moving.',
        ),
        const SizedBox(height: 20),
        TextField(
          controller: searchController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search by name or specialty',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in ['All', 'Coach', 'Nutrition Expert'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(item),
                    selected: serviceFilter == item,
                    onSelected: (_) {
                      setState(() {
                        serviceFilter = item;
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in ['Most Popular', 'Ratings'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(item),
                    selected: sortFilter == item,
                    onSelected: (_) {
                      setState(() {
                        sortFilter = item;
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Active subscriptions',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (activeExperts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('You do not have an active coach right now.'),
            ),
          ),
        ...activeExperts.map((expert) {
          final data = expert.data();
          final name = expertName(data);
          final expertiseType = (data['expertiseType'] as String?) ?? 'Coach';
          final expertProfileImageUrl = (data['profileImageUrl'] as String?)
              ?.trim();
          final request = activeRequests.firstWhere(
            (doc) => doc.data()['expertId'] == expert.id,
          );
          final subscriptionEndsAt =
              request.data()['subscriptionEndsAt'] as Timestamp?;
          final daysLeft = subscriptionEndsAt == null
              ? null
              : subscriptionEndsAt.toDate().difference(now).inDays + 1;
          final hasUnreadChat = unreadChatPartners.contains(expert.id);

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: const Color(
                            0xFFD4AF6A,
                          ).withValues(alpha: 0.16),
                          backgroundImage:
                              expertProfileImageUrl != null &&
                                  expertProfileImageUrl.isNotEmpty
                              ? NetworkImage(expertProfileImageUrl)
                              : null,
                          child:
                              expertProfileImageUrl == null ||
                                  expertProfileImageUrl.isEmpty
                              ? const Icon(
                                  Icons.person_rounded,
                                  color: Color(0xFFD4AF6A),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(expertiseType),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      subscriptionEndsAt == null
                          ? 'Subscription active'
                          : 'Until ${subscriptionEndsAt.toDate().day}/${subscriptionEndsAt.toDate().month}/${subscriptionEndsAt.toDate().year}'
                                '${daysLeft != null ? ' • $daysLeft day${daysLeft == 1 ? '' : 's'} left' : ''}',
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    otherUserId: expert.id,
                                    otherUserName: name,
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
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
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => rateExpert(
                              context: context,
                              expertId: expert.id,
                              expertName: name,
                            ),
                            child: const Text('Rate'),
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
        if (activeExperts.isNotEmpty) const SizedBox(height: 20),
        Text('Discover experts', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (experts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No experts match your filters right now.'),
            ),
          ),
        ...experts.map((expert) {
          final data = expert.data();
          final name = expertName(data);
          final bio = (data['bio'] as String?)?.trim();
          final expertProfileImageUrl = (data['profileImageUrl'] as String?)
              ?.trim();
          final expertiseType = (data['expertiseType'] as String?) ?? 'Coach';
          final monthlyPrice = (data['monthlyPrice'] as num?)?.toDouble() ?? 0;
          final averageRating =
              (data['averageRating'] as num?)?.toDouble() ?? 0;
          final ratingCount = (data['ratingCount'] as num?)?.toInt() ?? 0;
          final clientCount = (data['clientCount'] as num?)?.toInt() ?? 0;
          final bankAccountUsername =
              (data['bankAccountUsername'] as String?)?.trim() ?? '';
          final isAssigned = assignedIds.contains(expert.id);
          final requestStatus = requests[expert.id] ?? '';
          final hasPending = requestStatus == 'pending';

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFD4AF6A,
                            ).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(18),
                            image:
                                expertProfileImageUrl != null &&
                                    expertProfileImageUrl.isNotEmpty
                                ? DecorationImage(
                                    image: NetworkImage(expertProfileImageUrl),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child:
                              expertProfileImageUrl == null ||
                                  expertProfileImageUrl.isEmpty
                              ? const Icon(
                                  Icons.person,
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
                                name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(expertiseType),
                            ],
                          ),
                        ),
                        Text(
                          '\$${monthlyPrice.toStringAsFixed(0)}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(bio?.isNotEmpty == true ? bio! : 'No bio available'),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _InfoPill(
                          icon: Icons.star_rounded,
                          text: averageRating.toStringAsFixed(1),
                        ),
                        _InfoPill(
                          icon: Icons.groups_rounded,
                          text: '$clientCount clients',
                        ),
                        _InfoPill(
                          icon: Icons.reviews_rounded,
                          text: '$ratingCount ratings',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CoachDetailsScreen(
                                    expertId: expert.id,
                                    name: name,
                                    bio: bio?.isNotEmpty == true
                                        ? bio!
                                        : 'No bio available',
                                    expertiseType: expertiseType,
                                    monthlyPrice: monthlyPrice,
                                    averageRating: averageRating,
                                    ratingCount: ratingCount,
                                    clientCount: clientCount,
                                    isAssigned: isAssigned,
                                    hasPendingRequest: hasPending,
                                    bankAccountUsername: bankAccountUsername,
                                  ),
                                ),
                              );
                            },
                            child: const Text('View'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => sendAssignmentRequest(
                              context: context,
                              expertId: expert.id,
                              expertName: name,
                              expertiseType: expertiseType,
                              monthlyPrice: monthlyPrice,
                              bankAccountUsername: bankAccountUsername,
                              isAssigned: isAssigned,
                              hasPending: hasPending,
                            ),
                            child: Text(
                              isAssigned
                                  ? 'Assigned'
                                  : hasPending
                                  ? 'Pending'
                                  : 'Request',
                            ),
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

  Widget buildNotificationsTab(
    BuildContext context,
    QuerySnapshot<Map<String, dynamic>> requestSnapshot,
  ) {
    final requests = requestSnapshot.docs.toList()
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
      key: const ValueKey('user-notifications'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        buildHero(
          context,
          title: 'Your notifications',
          subtitle:
              'Track requests as they move from pending to accepted or rejected.',
        ),
        const SizedBox(height: 20),
        if (requests.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No notifications yet.'),
            ),
          ),
        ...requests.map((doc) {
          final data = doc.data();
          final status = (data['status'] as String?) ?? 'pending';
          final expertName = (data['expertName'] as String?) ?? 'Expert';
          final expertType = (data['expertType'] as String?) ?? 'Coach';
          final statusColor = switch (status) {
            'accepted' => Colors.green,
            'rejected' => Colors.redAccent,
            _ => Colors.orange,
          };

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(18),
                leading: CircleAvatar(
                  backgroundColor: statusColor.withValues(alpha: 0.12),
                  child: Icon(Icons.notifications, color: statusColor),
                ),
                title: Text('$expertName • $expertType'),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Request status: ${status.toUpperCase()}'),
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
    DocumentSnapshot<Map<String, dynamic>> userDoc,
  ) {
    final userData = userDoc.data() ?? {};
    final displayName = (userData['name'] as String?)?.trim().isNotEmpty == true
        ? userData['name'] as String
        : (userData['email'] as String? ?? 'Gymate User');
    final profileImageUrl = (userData['profileImageUrl'] as String?)?.trim();

    return ListView(
      key: const ValueKey('user-settings'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        buildHero(
          context,
          title: displayName,
          subtitle:
              'Manage your assigned experts, chat with them, and upload your latest reports.',
        ),
        const SizedBox(height: 18),
        Center(
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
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
                        size: 34,
                        color: Color(0xFFD4AF6A),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: isUploadingProfilePhoto ? null : uploadProfilePhoto,
                child: Text(
                  isUploadingProfilePhoto
                      ? 'Uploading photo...'
                      : 'Change Profile Photo',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const UploadScreen()),
            );
          },
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Manage InBody Reports'),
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

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: getCurrentUser(),
      builder: (context, userSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: getExperts(),
          builder: (context, expertSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: getMyRequests(),
              builder: (context, requestSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: getMyChats(),
                  builder: (context, chatSnapshot) {
                    if (userSnapshot.connectionState ==
                            ConnectionState.waiting ||
                        expertSnapshot.connectionState ==
                            ConnectionState.waiting ||
                        requestSnapshot.connectionState ==
                            ConnectionState.waiting ||
                        chatSnapshot.connectionState ==
                            ConnectionState.waiting) {
                      return const Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final userDoc = userSnapshot.data;
                    final experts = expertSnapshot.data;
                    final requests = requestSnapshot.data;
                    final chats = chatSnapshot.data;

                    if (userDoc == null ||
                        experts == null ||
                        requests == null ||
                        chats == null) {
                      return const Scaffold(
                        body: Center(child: Text('Unable to load dashboard')),
                      );
                    }

                    final userData = userDoc.data() ?? {};
                    final unreadNotificationDot = hasUnreadNotifications(
                      userData,
                      requests,
                    );
                    final unreadChatPartners = unreadChatPartnerIds(chats);
                    final hasUnreadChats = unreadChatPartners.isNotEmpty;

                    final pages = [
                      buildHomeTab(
                        context,
                        userDoc,
                        experts,
                        requests,
                        unreadChatPartners,
                      ),
                      buildNotificationsTab(context, requests),
                      buildSettingsTab(context, userDoc),
                    ];

                    return Scaffold(
                      body: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: pages[currentIndex],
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
                          const BottomNavigationBarItem(
                            icon: Icon(Icons.home_rounded),
                            label: 'Home',
                          ),
                          BottomNavigationBarItem(
                            icon: BadgeIcon(
                              icon: Icons.notifications_rounded,
                              showDot: unreadNotificationDot,
                            ),
                            label: 'Notifications',
                          ),
                          BottomNavigationBarItem(
                            icon: BadgeIcon(
                              icon: Icons.settings_rounded,
                              showDot: hasUnreadChats,
                            ),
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
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Text(text),
        ],
      ),
    );
  }
}
