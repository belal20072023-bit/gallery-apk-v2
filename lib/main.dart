import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MediaGalleryApp());
}

class MediaGalleryApp extends StatelessWidget {
  const MediaGalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'معرض الوسائط',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: const GalleryHomeScreen(),
    );
  }
}

class GalleryHomeScreen extends StatefulWidget {
  const GalleryHomeScreen({super.key});

  @override
  State<GalleryHomeScreen> createState() => _GalleryHomeScreenState();
}

class _GalleryHomeScreenState extends State<GalleryHomeScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = const [
    PhotosAndVideosTab(type: RequestType.image, title: 'الصور'),
    PhotosAndVideosTab(type: RequestType.video, title: 'الفيديو'),
    AudioLibraryTab(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: 'الصور',
          ),
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            selectedIcon: Icon(Icons.video_library),
            label: 'الفيديو',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music),
            label: 'الصوتيات',
          ),
        ],
      ),
    );
  }
}

class PhotosAndVideosTab extends StatefulWidget {
  final RequestType type;
  final String title;

  const PhotosAndVideosTab({
    super.key,
    required this.type,
    required this.title,
  });

  @override
  State<PhotosAndVideosTab> createState() => _PhotosAndVideosTabState();
}

class _PhotosAndVideosTabState extends State<PhotosAndVideosTab> {
  List<AssetEntity> _assets = [];
  Set<String> _favorites = {};
  bool _onlyFavorites = false;
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadFavoritesAndMedia();
  }

  Future<void> _loadFavoritesAndMedia() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final favList = prefs.getStringList('fav_assets') ?? [];
      _favorites = favList.toSet();

      final PermissionState permission =
          await PhotoManager.requestPermissionExtend();
      if (!permission.isAuth && !permission.hasAccess) {
        setState(() {
          _loading = false;
          _errorMessage = 'يرجى منح إذن الوصول إلى الوسائط من إعدادات الهاتف.';
        });
        return;
      }

      final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
        type: widget.type,
        onlyAll: true,
      );

      if (albums.isEmpty) {
        setState(() {
          _assets = [];
          _loading = false;
        });
        return;
      }

      final List<AssetEntity> items = await albums.first.getAssetListPaged(
        page: 0,
        size: 300,
      );

      setState(() {
        _assets = items;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _errorMessage = 'تعذر تحميل ${widget.title}: $e';
      });
    }
  }

  Future<void> _toggleFavorite(String id) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      if (_favorites.contains(id)) {
        _favorites.remove(id);
      } else {
        _favorites.add(id);
      }
    });
    await prefs.setStringList('fav_assets', _favorites.toList());
  }

  @override
  Widget build(BuildContext context) {
    final displayedItems = _onlyFavorites
        ? _assets.where((item) => _favorites.contains(item.id)).toList()
        : _assets;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.title} (${displayedItems.length})'),
        actions: [
          IconButton(
            tooltip: 'المفضلة فقط',
            icon: Icon(
              _onlyFavorites ? Icons.favorite : Icons.favorite_border,
              color: _onlyFavorites ? Colors.redAccent : null,
            ),
            onPressed: () {
              setState(() {
                _onlyFavorites = !_onlyFavorites;
              });
            },
          ),
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _loadFavoritesAndMedia,
          ),
        ],
      ),
      body: _buildBody(displayedItems),
    );
  }

  Widget _buildBody(List<AssetEntity> items) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  await PhotoManager.openSetting();
                },
                child: const Text('فتح الإعدادات'),
              ),
            ],
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return Center(child: Text('لا توجد ${widget.title} للعرض'));
    }

    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final asset = items[index];
        final isFav = _favorites.contains(asset.id);

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MediaViewerScreen(
                  asset: asset,
                  isFavorite: isFav,
                  onToggleFavorite: () => _toggleFavorite(asset.id),
                ),
              ),
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<Uint8List?>(
                future: asset.thumbnailDataWithSize(
                  const ThumbnailSize.square(240),
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.done &&
                      snapshot.data != null) {
                    return Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                    );
                  }
                  return Container(color: Colors.white10);
                },
              ),
              if (asset.type == AssetType.video)
                const Positioned(
                  bottom: 6,
                  left: 6,
                  child: Icon(
                    Icons.play_circle_fill,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              if (isFav)
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(
                    Icons.favorite,
                    color: Colors.redAccent,
                    size: 18,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class MediaViewerScreen extends StatefulWidget {
  final AssetEntity asset;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;

  const MediaViewerScreen({
    super.key,
    required this.asset,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  late bool _isFav;
  VideoPlayerController? _videoController;
  bool _videoReady = false;

  @override
  void initState() {
    super.initState();
    _isFav = widget.isFavorite;
    if (widget.asset.type == AssetType.video) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    final File? file = await widget.asset.file;
    if (file == null || !mounted) return;
    final controller = VideoPlayerController.file(file);
    await controller.initialize();
    await controller.play();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _videoController = controller;
      _videoReady = true;
    });
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.asset.type == AssetType.video;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        title: Text(widget.asset.title ?? 'معاينة'),
        actions: [
          IconButton(
            icon: Icon(
              _isFav ? Icons.favorite : Icons.favorite_border,
              color: _isFav ? Colors.redAccent : Colors.white,
            ),
            onPressed: () {
              widget.onToggleFavorite();
              setState(() {
                _isFav = !_isFav;
              });
            },
          ),
        ],
      ),
      body: Center(
        child: isVideo ? _buildVideoPlayer() : _buildImageViewer(),
      ),
      floatingActionButton: isVideo && _videoReady && _videoController != null
          ? FloatingActionButton(
              onPressed: () {
                setState(() {
                  if (_videoController!.value.isPlaying) {
                    _videoController!.pause();
                  } else {
                    _videoController!.play();
                  }
                });
              },
              child: Icon(
                _videoController!.value.isPlaying
                    ? Icons.pause
                    : Icons.play_arrow,
              ),
            )
          : null,
    );
  }

  Widget _buildImageViewer() {
    return FutureBuilder<File?>(
      future: widget.asset.file,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.data != null) {
          return InteractiveViewer(
            child: Image.file(snapshot.data!, fit: BoxFit.contain),
          );
        }
        return const CircularProgressIndicator();
      },
    );
  }

  Widget _buildVideoPlayer() {
    if (!_videoReady || _videoController == null) {
      return const CircularProgressIndicator();
    }
    return AspectRatio(
      aspectRatio: _videoController!.value.aspectRatio,
      child: VideoPlayer(_videoController!),
    );
  }
}

class AudioLibraryTab extends StatefulWidget {
  const AudioLibraryTab({super.key});

  @override
  State<AudioLibraryTab> createState() => _AudioLibraryTabState();
}

class _AudioLibraryTabState extends State<AudioLibraryTab> {
  final OnAudioQuery _audioQuery = OnAudioQuery();
  final AudioPlayer _audioPlayer = AudioPlayer();
  List<SongModel> _songs = [];
  int? _playingIndex;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    setState(() => _loading = true);
    final granted = await _audioQuery.permissionsStatus();
    if (!granted) {
      await _audioQuery.permissionsRequest();
    }
    final songs = await _audioQuery.querySongs(
      sortType: SongSortType.TITLE,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
      ignoreCase: true,
    );
    if (!mounted) return;
    setState(() {
      _songs = songs;
      _loading = false;
    });
  }

  Future<void> _toggleSong(int index, SongModel song) async {
    try {
      if (_playingIndex == index && _audioPlayer.playing) {
        await _audioPlayer.pause();
        setState(() {});
        return;
      }
      if (song.uri != null) {
        await _audioPlayer.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
        setState(() => _playingIndex = index);
        await _audioPlayer.play();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('الصوتيات (${_songs.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSongs,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _songs.isEmpty
              ? const Center(child: Text('لا توجد ملفات صوتية على الجهاز'))
              : ListView.builder(
                  itemCount: _songs.length,
                  itemBuilder: (context, index) {
                    final song = _songs[index];
                    final isCurrent = _playingIndex == index;
                    final isPlaying = isCurrent && _audioPlayer.playing;

                    return ListTile(
                      leading: const Icon(Icons.music_note),
                      title: Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        song.artist ?? 'فنان غير معروف',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          isPlaying ? Icons.pause_circle : Icons.play_circle,
                        ),
                        onPressed: () => _toggleSong(index, song),
                      ),
                    );
                  },
                ),
    );
  }
}
