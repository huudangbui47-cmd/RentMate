import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/favorite_service.dart';
import '../services/item_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../widgets/ui.dart';
import 'item_detail_screen.dart';

/// Đồ đã bấm tim: lưới 2 cột thẻ trắng như "Popular vehicles" của mẫu. Bỏ tim là món biến mất khỏi danh sách.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late Future<List<Item>> _future = FavoriteService().getFavorites();

  Future<void> _reload() async {
    setState(() {
      _future = FavoriteService().getFavorites();
    });
    await _future;
  }

  Future<void> _open(Item item) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id)));
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RcAppBar(title: Text(tr('Yêu thích'))),
      body: FutureBuilder<List<Item>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorView(message: errorText(snap.error!), onRetry: _reload);
          return ValueListenableBuilder<Set<int>>(
            valueListenable: FavoriteCenter.ids,
            builder: (context, ids, _) {
              final list = snap.data!.where((i) => ids.contains(i.id)).toList();
              return RefreshIndicator(
                onRefresh: _reload,
                child: list.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(pagePadding),
                        children: [
                          RcCard(
                            child: EmptyView(
                              icon: Icons.favorite_border_rounded,
                              title: tr('Chưa có món yêu thích'),
                              subtitle: tr('Bấm hình trái tim ở món đồ để lưu lại xem sau.'),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(pagePadding, 10, pagePadding, 28),
                        children: [
                          for (var i = 0; i < list.length; i += 2) ...[
                            if (i > 0) const SizedBox(height: 18),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _card(list[i])),
                                const SizedBox(width: 12),
                                Expanded(child: i + 1 < list.length ? _card(list[i + 1]) : const SizedBox()),
                              ],
                            ),
                          ],
                        ],
                      ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _card(Item item) => UbiProductCard(item: item, onTap: () => _open(item));
}
