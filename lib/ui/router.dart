import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/i18n/strings.dart';

import 'screens/novels/novel_browse_screen.dart';
import 'screens/novels/novel_detail_screen.dart';
import 'screens/novels/novel_global_search_screen.dart';
import 'screens/novels/novel_reader_screen.dart';
import 'screens/novels/novel_repos_screen.dart';
import 'screens/novels/novel_sources_screen.dart';
import 'screens/sources/comic_global_search_screen.dart';
import 'screens/sources/downloads_screen.dart';
import 'screens/app_settings_screen.dart';
import 'screens/backup_screen.dart';
import 'screens/migrate_screen.dart';
import 'screens/crash_log_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/updates_screen.dart';
import 'screens/sources/source_browse_screen.dart';
import 'screens/sources/source_favorites_screen.dart';
import 'screens/sources/source_history_screen.dart';
import 'screens/sources/source_manga_screen.dart';
import 'screens/sources/source_reader_screen.dart';
import 'screens/sources/source_repos_screen.dart';
import 'screens/opds_screens.dart';
import 'screens/sources/source_webview_screen.dart';
import 'screens/sources/sources_screen.dart';
import 'shell/main_shell.dart';
import 'widgets/cover_hero.dart' show SeriesPreview;

final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// [genre]: buka jelajah langsung terfilter/tercari menurut genre (ketuk genre di detail).
String sourceBrowseLocation(String sourceId, {String? genre}) => Uri(
      path: '/source/${Uri.encodeComponent(sourceId)}',
      queryParameters: genre == null || genre.isEmpty ? null : {'genre': genre},
    ).toString();

String sourceMangaLocation(String sourceId, String mangaUrl) => Uri(
      path: '/source/${Uri.encodeComponent(sourceId)}/manga',
      queryParameters: {'url': mangaUrl},
    ).toString();

String sourceReaderLocation(String sourceId, String mangaUrl, String chapterUrl) => Uri(
      path: '/source/${Uri.encodeComponent(sourceId)}/read',
      queryParameters: {'manga': mangaUrl, 'chapter': chapterUrl},
    ).toString();

/// [query]: buka jelajah novel langsung mencari teks itu (ketuk genre di detail).
String novelBrowseLocation(String pluginId, {String? query}) => Uri(
      path: '/novel/${Uri.encodeComponent(pluginId)}',
      queryParameters: query == null || query.isEmpty ? null : {'q': query},
    ).toString();

String novelDetailLocation(String pluginId, String path) => Uri(
      path: '/novel/${Uri.encodeComponent(pluginId)}/info',
      queryParameters: {'path': path},
    ).toString();

String novelReaderLocation(String pluginId, String novelPath, String chapterPath, {int page = 1}) => Uri(
      path: '/novel/${Uri.encodeComponent(pluginId)}/read',
      queryParameters: {'novel': novelPath, 'chapter': chapterPath, if (page > 1) 'page': '$page'},
    ).toString();

String novelGlobalSearchLocation([String query = '']) =>
    Uri(path: '/novel-search', queryParameters: query.isEmpty ? null : {'q': query}).toString();

String comicGlobalSearchLocation([String query = '']) =>
    Uri(path: '/source-search', queryParameters: query.isEmpty ? null : {'q': query}).toString();

String migrateLocation(String sourceId, String url, String title) =>
    Uri(path: '/migrate', queryParameters: {'source': sourceId, 'url': url, 'title': title}).toString();

/// [storagePluginId]: plugin novel yang membaca `localStorage` situs; isi
/// storage WebView disalin ke plugin saat layar ditutup.
String sourceWebViewLocation(String url, {String? storagePluginId}) => Uri(
      path: '/webview',
      queryParameters: {'url': url, if (storagePluginId != null) 'plugin': storagePluginId},
    ).toString();

/// Rute:
///   /sources, /novels, /favorites,         → tab
///   /history, /settings
///   /source/:sid                           → jelajah satu sumber on-device
///   /source/:sid/manga?url=                → detail seri dari sumber
///   /source/:sid/read?manga=&chapter=      → pembaca bab dari sumber
///   /novels                                → tab sumber novel (plugin LNReader)
///   /novel/:pid, /novel/:pid/info?path=,   → jelajah, detail, pembaca novel
///   /novel/:pid/read?novel=&chapter=&page=
final routerProvider = Provider<GoRouter>((ref) {
  final tabs = <ShellTab>[
    const ShellTab('/sources', Icons.collections_bookmark_outlined, Icons.collections_bookmark, 'Komik'),
    const ShellTab('/novels', Icons.menu_book_outlined, Icons.menu_book, 'Novel'),
    const ShellTab('/favorites', Icons.favorite_outline, Icons.favorite, 'Favorit'),
    const ShellTab('/settings', Icons.settings_outlined, Icons.settings, 'Pengaturan'),
  ];

  Widget tabScreen(String path) => switch (path) {
        '/favorites' => const SourceFavoritesScreen(),
        '/novels' => const NovelSourcesScreen(),
        '/settings' => const AppSettingsScreen(),
        _ => const SourcesScreen(),
      };

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/sources',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell, tabs: tabs),
        branches: [
          for (final tab in tabs)
            StatefulShellBranch(routes: [
              GoRoute(path: tab.path, builder: (_, __) => tabScreen(tab.path)),
            ]),
        ],
      ),
      // Riwayat: dibuka dari app bar Favorit (bukan tab lagi).
      GoRoute(
        path: '/history',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const SourceHistoryScreen(),
      ),
      GoRoute(
        path: '/migrate',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => MigrateScreen(
          sourceId: state.uri.queryParameters['source'] ?? '',
          url: state.uri.queryParameters['url'] ?? '',
          title: state.uri.queryParameters['title'] ?? '',
        ),
      ),
      // Lokasi lama (sebelum Pengaturan jadi tab).
      GoRoute(path: '/app-settings', redirect: (_, __) => '/settings'),
      GoRoute(
        path: '/novel-repos',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const NovelReposScreen(),
      ),
      GoRoute(
        path: '/source-repos',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const SourceReposScreen(),
      ),
      GoRoute(
        path: '/opds',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const OpdsServersScreen(),
      ),
      GoRoute(
        path: '/opds/browse',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => OpdsBrowseScreen(
          serverId: state.uri.queryParameters['server'] ?? '',
          url: state.uri.queryParameters['url'],
        ),
      ),
      GoRoute(
        path: '/backup',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const BackupScreen(),
      ),
      GoRoute(
        path: '/crash-log',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const CrashLogScreen(),
      ),
      GoRoute(
        path: '/stats',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const StatsScreen(),
      ),
      GoRoute(
        path: '/updates',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const UpdatesScreen(),
      ),
      GoRoute(
        path: '/downloads',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, __) => const DownloadsScreen(),
      ),
      GoRoute(
        path: '/webview',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => SourceWebViewScreen(
          url: state.uri.queryParameters['url'] ?? '',
          storagePluginId: state.uri.queryParameters['plugin'],
        ),
      ),
      GoRoute(
        path: '/source-search',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => ComicGlobalSearchScreen(initialQuery: state.uri.queryParameters['q'] ?? ''),
      ),
      GoRoute(
        path: '/novel-search',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => NovelGlobalSearchScreen(initialQuery: state.uri.queryParameters['q'] ?? ''),
      ),
      GoRoute(
        path: '/novel/:pid',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => NovelBrowseScreen(
          pluginId: state.pathParameters['pid'] ?? '',
          initialQuery: state.uri.queryParameters['q'],
        ),
        routes: [
          GoRoute(
            path: 'info',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) => NovelDetailScreen(
              pluginId: state.pathParameters['pid'] ?? '',
              path: state.uri.queryParameters['path'] ?? '',
              preview: state.extra is SeriesPreview ? state.extra as SeriesPreview : null,
            ),
          ),
          GoRoute(
            path: 'read',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) => NovelReaderScreen(
              pluginId: state.pathParameters['pid'] ?? '',
              novelPath: state.uri.queryParameters['novel'] ?? '',
              chapterPath: state.uri.queryParameters['chapter'] ?? '',
              page: int.tryParse(state.uri.queryParameters['page'] ?? '') ?? 1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/source/:sid',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => SourceBrowseScreen(
          sourceId: state.pathParameters['sid'] ?? '',
          genre: state.uri.queryParameters['genre'],
        ),
        routes: [
          GoRoute(
            path: 'manga',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) => SourceMangaScreen(
              sourceId: state.pathParameters['sid'] ?? '',
              url: state.uri.queryParameters['url'] ?? '',
              preview: state.extra is SeriesPreview ? state.extra as SeriesPreview : null,
            ),
          ),
          GoRoute(
            path: 'read',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) => SourceReaderScreen(
              sourceId: state.pathParameters['sid'] ?? '',
              mangaUrl: state.uri.queryParameters['manga'] ?? '',
              chapterUrl: state.uri.queryParameters['chapter'] ?? '',
            ),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text(trp('Halaman tidak ditemukan: {uri}', {'uri': state.uri}))),
    ),
  );
});
