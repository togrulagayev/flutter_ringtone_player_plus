package com.togrulagayev.flutter_ringtone_player_plus

import io.flutter.embedding.engine.plugins.FlutterPlugin

class FlutterRingtonePlayerPlusPlugin : FlutterPlugin {
    private var events: PlaybackEvents? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val events = PlaybackEvents()
        PlaybackStatesStreamHandler.register(binding.binaryMessenger, events)
        val player = sharedPlayer.attach(events) { listener ->
            RingtonePlayer(binding.applicationContext, binding.flutterAssets, listener)
        }
        RingtonePlayerHostApi.setUp(binding.binaryMessenger, player)
        this.events = events
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        RingtonePlayerHostApi.setUp(binding.binaryMessenger, null)
        events?.let { sharedPlayer.detach(it) }
        events = null
    }

    private companion object {
        // Every engine of the process runs its platform channels on the main thread, so the
        // shared player needs no lock.
        val sharedPlayer = SharedPlayer()
    }
}
