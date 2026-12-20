
package com.omeda.arc;

import android.content.Context;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.net.Uri;
import androidx.media3.common.AudioAttributes;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Streams the widget's selected tracks without opening another activity. */
@androidx.media3.common.util.UnstableApi
final class WidgetStream {
    private final ExoPlayer player;
    private final MediaSession session;
    private List<Map<String, String>> queue = java.util.Collections.emptyList();
    private String error;

    WidgetStream(Context context) {
        var source = new DefaultHttpDataSource.Factory()
                .setUserAgent("Arc Launcher")
                .setConnectTimeoutMs(12000)
                .setReadTimeoutMs(15000);
        player = new ExoPlayer.Builder(context)
                .setMediaSourceFactory(new DefaultMediaSourceFactory(source)).build();
        player.setAudioAttributes(new AudioAttributes.Builder().setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(), true);
        player.setHandleAudioBecomingNoisy(true);
        player.setTrackSelectionParameters(player.getTrackSelectionParameters()
                .buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, true).build());
        session = new MediaSession(context, "Arc widget stream");
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { resume(); }
            @Override public void onPause() { player.pause(); }
            @Override public void onStop() { clear(); }
            @Override public void onSkipToNext() { control("next"); }
            @Override public void onSkipToPrevious() { control("previous"); }
        });
        player.addListener(new Player.Listener() {
            @Override public void onEvents(Player ignored, Player.Events events) { publish(); }
            @Override public void onPlayerError(PlaybackException failure) {
                error = "This stream could not be played";
                android.util.Log.w("ArcWidgets", "Archive stream failed: " + failure.getErrorCodeName(), failure);
                publish();
            }
        });
    }

    boolean selected() { return !queue.isEmpty(); }

    void load(List<Map<String, String>> tracks, int selected) {
        if (tracks == null || selected < 0 || selected >= tracks.size()) return;
        var items = new ArrayList<MediaItem>();
        for (var track : tracks) {
            var uri = Uri.parse(track.get("url"));
            String host = uri.getHost();
            String path = uri.getPath();
            boolean archive = "archive.org".equals(host) && path != null && path.startsWith("/download/");
            boolean preview = host != null && (host.equals("dzcdn.net") || host.endsWith(".dzcdn.net"))
                    && path != null && path.endsWith(".mp3");
            boolean audius = "api.audius.co".equals(host) && path != null
                    && path.matches("/v1/tracks/[A-Za-z0-9]+/stream");
            if (!"https".equals(uri.getScheme()) || !(archive || preview || audius)) {
                throw new IllegalArgumentException("Invalid stream URL");
            }
            items.add(MediaItem.fromUri(uri));
        }
        queue = tracks;
        error = null;
        player.setMediaItems(items, selected, 0);
        player.prepare();
        player.play();
        publish();
    }

    private void resume() {
        if (!selected()) return;
        if (error != null) {
            error = null;
            player.prepare();
        } else if (player.getPlaybackState() == Player.STATE_ENDED) {
            player.seekTo(0);
        }
        player.play();
    }

    void control(String action) {
        switch (action) {
            case "previous" -> {
                if (player.hasPreviousMediaItem()) {
                    error = null;
                    player.seekToPreviousMediaItem();
                    if (player.getPlaybackState() == Player.STATE_IDLE) player.prepare();
                }
            }
            case "next" -> {
                if (player.hasNextMediaItem()) {
                    error = null;
                    player.seekToNextMediaItem();
                    if (player.getPlaybackState() == Player.STATE_IDLE) player.prepare();
                }
            }
            default -> {
                if (player.getPlayWhenReady() && error == null
                        && player.getPlaybackState() != Player.STATE_ENDED) player.pause();
                else resume();
            }
        }
    }

    private void publish() {
        final boolean selected = selected();
        session.setActive(selected);
        if (!selected) return;
        var track = queue.get(player.getCurrentMediaItemIndex());
        session.setMetadata(new MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, track.get("title"))
                .putString(MediaMetadata.METADATA_KEY_ARTIST, track.get("artist")).build());
        int state = error != null ? PlaybackState.STATE_ERROR
                : player.getPlaybackState() == Player.STATE_BUFFERING ? PlaybackState.STATE_BUFFERING
                : player.isPlaying() ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED;
        long actions = PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE
                | PlaybackState.ACTION_PLAY_PAUSE | PlaybackState.ACTION_STOP;
        if (player.hasPreviousMediaItem()) actions |= PlaybackState.ACTION_SKIP_TO_PREVIOUS;
        if (player.hasNextMediaItem()) actions |= PlaybackState.ACTION_SKIP_TO_NEXT;
        session.setPlaybackState(new PlaybackState.Builder()
                .setState(state, player.getCurrentPosition(), player.isPlaying() ? 1 : 0)
                .setActions(actions).build());
    }

    Map<String, Object> state() {
        var result = new HashMap<String, Object>();
        if (!selected()) return result;
        var track = queue.get(player.getCurrentMediaItemIndex());
        result.put("nativeStream", true);
        result.put("active", true);
        result.put("playing", player.isPlaying());
        result.put("loading", player.getPlaybackState() == Player.STATE_BUFFERING);
        result.put("title", track.get("title"));
        result.put("artist", track.get("artist"));
        result.put("source", track.get("source"));
        result.put("previous", player.hasPreviousMediaItem());
        result.put("next", player.hasNextMediaItem());
        if (error != null) result.put("error", error);
        if (player.getDuration() > 0) {
            result.put("progress", Math.min(1d, (double) player.getCurrentPosition() / player.getDuration()));
        }
        return result;
    }

    void clear() {
        queue = java.util.Collections.emptyList();
        player.stop();
        player.clearMediaItems();
        session.setActive(false);
    }

    void close() {
        clear();
        player.release();
        session.release();
    }
}

