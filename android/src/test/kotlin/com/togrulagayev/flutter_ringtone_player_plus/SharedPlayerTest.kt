package com.togrulagayev.flutter_ringtone_player_plus

import android.content.Context
import android.media.MediaPlayer
import io.flutter.embedding.engine.plugins.FlutterPlugin
import java.io.File
import kotlinx.coroutines.async
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.kotlin.argumentCaptor
import org.mockito.kotlin.mock
import org.mockito.kotlin.never
import org.mockito.kotlin.verify
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 35])
class SharedPlayerTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val mediaPlayers = mutableListOf<MediaPlayer>()
    private val shared = SharedPlayer()
    private var created = 0

    private fun TestScope.create(listener: PlaybackListener): RingtonePlayer {
        created++
        return RingtonePlayer(
            context,
            mock<FlutterPlugin.FlutterAssets>(),
            listener,
            UnconfinedTestDispatcher(testScheduler),
            createMediaPlayer = { mock<MediaPlayer>().also { mediaPlayers += it } },
        )
    }

    private suspend fun TestScope.startPlaying(player: RingtonePlayer) {
        val file = File.createTempFile("sound", ".wav", context.cacheDir)
        val playing = async {
            player.play(
                PlatformPlayRequest(
                    sourceType = PlatformSourceType.FILE,
                    path = file.path,
                    gain = 1.0,
                    looping = true,
                    usage = PlatformSoundUsage.ALARM,
                ),
            )
        }
        runCurrent()
        val mediaPlayer = mediaPlayers.last()
        val prepared = argumentCaptor<MediaPlayer.OnPreparedListener>()
        verify(mediaPlayer).setOnPreparedListener(prepared.capture())
        prepared.firstValue.onPrepared(mediaPlayer)
        playing.await()
    }

    @Test
    fun `engines share one player`() = runTest {
        val first = shared.attach(RecordingListener()) { create(it) }
        val second = shared.attach(RecordingListener()) { create(it) }

        assertSame(first, second)
        assertEquals(1, created)
    }

    @Test
    fun `every engine gets the events of the shared player`() = runTest {
        val ui = RecordingListener()
        val background = RecordingListener()
        val player = shared.attach(ui) { create(it) }
        shared.attach(background) { create(it) }

        startPlaying(player)
        player.stop()

        val expected = listOf(PlatformPlaybackState.PLAYING, PlatformPlaybackState.STOPPED)
        assertEquals(expected, ui.states)
        assertEquals(expected, background.states)
    }

    @Test
    fun `a detached engine gets no more events`() = runTest {
        val ui = RecordingListener()
        val background = RecordingListener()
        val player = shared.attach(ui) { create(it) }
        shared.attach(background) { create(it) }
        shared.detach(background)

        startPlaying(player)

        assertEquals(listOf(PlatformPlaybackState.PLAYING), ui.states)
        assertEquals(emptyList<PlatformPlaybackState>(), background.states)
    }

    @Test
    fun `the sound plays until the last engine detaches`() = runTest {
        val ui = RecordingListener()
        val background = RecordingListener()
        val player = shared.attach(background) { create(it) }
        shared.attach(ui) { create(it) }
        startPlaying(player)

        shared.detach(background)
        verify(mediaPlayers.single(), never()).release()

        shared.detach(ui)
        verify(mediaPlayers.single()).release()
    }

    @Test
    fun `an engine after the last one detached gets a new player`() = runTest {
        val listener = RecordingListener()
        val first = shared.attach(listener) { create(it) }
        shared.detach(listener)

        val second = shared.attach(listener) { create(it) }

        assertEquals(2, created)
        assertNotSame(first, second)
    }
}
