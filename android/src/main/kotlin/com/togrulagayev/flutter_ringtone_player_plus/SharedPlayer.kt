package com.togrulagayev.flutter_ringtone_player_plus

/**
 * Keeps one player for all Flutter engines in the process. A sound that one engine starts can
 * then be stopped from another engine, for example from a background isolate.
 */
internal class SharedPlayer : PlaybackListener {
    private val listeners = LinkedHashSet<PlaybackListener>()
    private var player: RingtonePlayer? = null

    /**
     * Adds [listener] for the events of the shared player. Creates the player with [create] if
     * no engine uses it at this time.
     */
    fun attach(listener: PlaybackListener, create: (PlaybackListener) -> RingtonePlayer): RingtonePlayer {
        listeners += listener
        return player ?: create(this).also { player = it }
    }

    /** Removes [listener]. Disposes the player when no listener remains. */
    fun detach(listener: PlaybackListener) {
        listeners -= listener
        if (listeners.isEmpty()) {
            player?.dispose()
            player = null
        }
    }

    override fun onStateChanged(state: PlatformPlaybackState) {
        listeners.toList().forEach { it.onStateChanged(state) }
    }

    override fun onError(error: FlutterError) {
        listeners.toList().forEach { it.onError(error) }
    }
}
