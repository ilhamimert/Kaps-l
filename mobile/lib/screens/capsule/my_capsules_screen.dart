import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/capsule_model.dart';
import '../../services/capsule_service.dart';
import '../../theme/app_theme.dart';

/// Bırakılan kapsüller ve gelen cevaplar. Bir cevaba karşılık vermek eşleşme açar.
class MyCapsulesScreen extends StatefulWidget {
  const MyCapsulesScreen({super.key});

  @override
  State<MyCapsulesScreen> createState() => _MyCapsulesScreenState();
}

class _MyCapsulesScreenState extends State<MyCapsulesScreen> {
  final _service = CapsuleService();
  late Future<(List<CapsuleModel>, List<CapsuleReply>)> _data = _load();
  String? _accepting;

  Future<(List<CapsuleModel>, List<CapsuleReply>)> _load() async =>
      (await _service.getMyCapsules(), await _service.getReplies());

  Future<void> _accept(CapsuleReply reply) async {
    setState(() => _accepting = reply.unlockId);
    try {
      final matchId = await _service.acceptReply(reply.unlockId);
      if (mounted) context.go('/chat/$matchId');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Eşleşme açılamadı'), backgroundColor: Colors.red),
        );
        setState(() => _accepting = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Bıraktığım Kapsüller'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () => context.go('/profile'),
        ),
      ),
      body: FutureBuilder<(List<CapsuleModel>, List<CapsuleReply>)>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _data = _load()),
                child: const Text('Yüklenemedi, tekrar dene'),
              ),
            );
          }
          final (capsules, replies) = snapshot.data!;
          if (capsules.isEmpty) {
            return const Center(child: Text('Henüz kapsül bırakmadın'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: capsules.length,
            itemBuilder: (context, i) => _capsuleCard(
              capsules[i],
              replies.where((r) => r.capsuleId == capsules[i].id).toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _capsuleCard(CapsuleModel capsule, List<CapsuleReply> replies) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${capsule.moodEmoji} ${capsule.contentText}',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (replies.isEmpty)
            const Text('Henüz cevap yok', style: TextStyle(color: AppTheme.textSecondary)),
          for (final reply in replies) _replyRow(reply),
        ],
      ),
    );
  }

  Widget _replyRow(CapsuleReply reply) {
    final matchId = reply.matchId;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(reply.replyText),
      subtitle: Text(reply.authorName,
          style: const TextStyle(color: AppTheme.textSecondary)),
      trailing: TextButton(
        onPressed: _accepting != null
            ? null
            : matchId != null
                ? () => context.go('/chat/$matchId')
                : () => _accept(reply),
        child: Text(matchId != null ? 'Sohbet' : 'Karşılık ver'),
      ),
    );
  }
}
