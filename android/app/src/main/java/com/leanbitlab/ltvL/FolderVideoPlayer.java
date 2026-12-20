package com.omeda.arc;

import android.content.Context;
import android.net.Uri;
import android.os.Build;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.VideoSize;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.view.TextureRegistry;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.Map;

/** Muted playback of files from a user-selected wallpaper folder. */
@UnstableApi
final class FolderVideoPlayer {
    private final Context context;
    private final TextureRegistry textures;
    private ExoPlayer player;
    private TextureRegistry.SurfaceProducer surface;
    private MethodChannel.Result pending;

    FolderVideoPlayer(Context context, TextureRegistry textures) {
        this.context = context;
        this.textures = textures;
    }

    void play(String source, MethodChannel.Result result) {
        close();
        Uri uri = Uri.parse(source);
        if (!"content".equals(uri.getScheme())) {
            result.error("bad_video_uri", "Expected a file from Android Files", null);
            return;
        }
        pending = result;
        try {
            var renderers = new DefaultRenderersFactory(context).setEnableDecoderFallback(true);
            if ("pc_x86_64".equals(Build.DEVICE)) {
                renderers.setMediaCodecSelector((mime, secure, tunneled) -> {
                    var codecs = new ArrayList<>(
                            MediaCodecSelector.DEFAULT.getDecoderInfos(mime, secure, tunneled));
                    // The PC vendor decoder has aborted during wallpaper rotation.
                    codecs.sort(Comparator.comparing(codec -> !codec.softwareOnly));
                    return codecs;
                });
            }
            surface = textures.createSurfaceProducer();
            player = new ExoPlayer.Builder(context, renderers).build();
            surface.setCallback(new TextureRegistry.SurfaceProducer.Callback() {
                @Override public void onSurfaceAvailable() {
                    if (player != null && surface != null) player.setVideoSurface(surface.getSurface());
                }

                @Override public void onSurfaceCleanup() {
                    if (player != null) player.setVideoSurface(null);
                }
            });
            player.setVideoSurface(surface.getSurface());
            player.setVolume(0);
            player.setRepeatMode(Player.REPEAT_MODE_ONE);
            player.setTrackSelectionParameters(player.getTrackSelectionParameters()
                    .buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true).build());
            player.addListener(new Player.Listener() {
                @Override public void onVideoSizeChanged(VideoSize size) {
                    if (pending == null || size.width <= 0 || size.height <= 0) return;
                    var ready = pending;
                    pending = null;
                    ready.success(Map.of("texture", surface.id(),
                            "width", size.width, "height", size.height));
                }

                @Override public void onPlayerError(PlaybackException failure) {
                    fail(failure.getErrorCodeName());
                }
            });
            player.setMediaItem(MediaItem.fromUri(uri));
            player.prepare();
            player.play();
        } catch (RuntimeException failure) {
            fail("Could not open the video");
        }
    }

    private void fail(String message) {
        if (pending != null) pending.error("folder_video_playback", message, null);
        pending = null;
        close();
    }

    void close() {
        if (pending != null) pending.error("folder_video_cancelled", "Video closed", null);
        pending = null;
        if (player != null) player.release();
        player = null;
        if (surface != null) surface.release();
        surface = null;
    }
}
