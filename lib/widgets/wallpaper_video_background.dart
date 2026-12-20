/*
 * FLauncher
 * Copyright (C) 2026 Meddouri Badis
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../flauncher_channel.dart';

class WallpaperVideoBackground extends StatefulWidget {
  const WallpaperVideoBackground({
    super.key,
    this.file,
    this.uri,
  }) : assert(file != null || uri != null);

  /// Local video file (Arc's own video wallpaper).
  final File? file;

  /// Remote or content uri to stream (provider plugin wallpapers). Never
  /// downloaded: the player streams it.
  final String? uri;

  @override
  State<WallpaperVideoBackground> createState() =>
      _WallpaperVideoBackgroundState();
}

class _WallpaperVideoBackgroundState extends State<WallpaperVideoBackground>
    with WidgetsBindingObserver {
  static Future<void> _handoff = Future.value();
  static _WallpaperVideoBackgroundState? _decoderOwner;
  VideoPlayerController? _controller;
  Map<String, int>? _folderTexture;
  bool _usingFolderPlayer = false;
  bool _visible = false;
  bool _foreground = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    if (visible == _visible) return;
    _visible = visible;
    _updatePlayback();
  }

  @override
  void didUpdateWidget(WallpaperVideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path || oldWidget.uri != widget.uri) {
      _updatePlayback();
    }
  }

  void _updatePlayback() {
    final request = ++_request;
    void queueUpdate() {
      _handoff = _handoff.then((_) async {
        if (request != _request) return;
        if (!mounted || !_visible || !_foreground) {
          await _releaseDecoder();
          return;
        }
        // Wait for the platform to release the old codec before opening another.
        await _decoderOwner?._releaseDecoder();
        if (!mounted || request != _request) return;
        await _initController();
      });
    }

    if (mounted && _visible && _foreground) {
      WidgetsBinding.instance.addPostFrameCallback((_) => queueUpdate());
      WidgetsBinding.instance.ensureVisualUpdate();
    } else {
      queueUpdate();
    }
  }

  Future<void> _initController() async {
    final VideoPlayerController controller;
    final uri = widget.uri;
    if (uri != null && Uri.parse(uri).pathSegments.firstOrNull == 'tree') {
      _decoderOwner = this;
      _usingFolderPlayer = true;
      try {
        final texture = await FLauncherChannel().playFolderWallpaper(uri)
            .timeout(const Duration(seconds: 8));
        if (mounted && _visible && _foreground) setState(() => _folderTexture = texture);
      } catch (error) {
        debugPrint('Folder wallpaper playback failed: $error');
        await _releaseDecoder();
      }
      return;
    }
    if (uri != null) {
      final resource = Uri.parse(uri);
      controller = resource.scheme == 'content'
          ? VideoPlayerController.contentUri(resource)
          : VideoPlayerController.networkUrl(resource);
    } else {
      controller = VideoPlayerController.file(widget.file!);
    }
    _controller = controller;
    _decoderOwner = this;
    try {
      await controller.initialize().timeout(const Duration(seconds: 8));
      if (!mounted || !_visible || !_foreground) return;
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      if (mounted) setState(() {});
    } catch (error) {
      debugPrint('Video wallpaper initialization failed: $error');
      await _releaseDecoder();
    }
  }

  Future<void> _releaseDecoder() async {
    final controller = _controller;
    _controller = null;
    _folderTexture = null;
    if (_decoderOwner == this) _decoderOwner = null;
    try {
      if (_usingFolderPlayer) {
        _usingFolderPlayer = false;
        await FLauncherChannel().stopFolderWallpaper();
      }
      await controller?.dispose();
    } catch (error) {
      debugPrint('Could not release wallpaper decoder: $error');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _visible = false;
    _updatePlayback();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _updatePlayback();
  }

  @override
  Widget build(BuildContext context) {
    final texture = _folderTexture;
    if (texture != null) {
      return _coverVideo(
        Size(texture['width']!.toDouble(), texture['height']!.toDouble()),
        Texture(textureId: texture['texture']!),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Colors.black);
    }

    return _coverVideo(controller.value.size, VideoPlayer(controller));
  }

  Widget _coverVideo(Size size, Widget video) => RepaintBoundary(
        child: SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: RepaintBoundary(child: video),
        ),
      ),
    ));
}
