package com.godot.game;

import android.app.Activity;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;

import java.util.ArrayList;
import java.util.Arrays;

/**
 * Voice orders (Guillaume 2026-12-20: "it should not cost per order", "only native"): the phone's OWN on-device
 * speech recognizer, nothing else. Audio never leaves the phone and no speech model ships with the game.
 * Called from GDScript through JavaClassWrapper (main.gd, talk_*). No callbacks into Godot: the game polls state(),
 * partial() and results() every frame. Every call that touches the recognizer runs on the UI thread.
 * Copied into the gradle build by tools/android/patch_build.py.
 */
public class Speech {
	private static SpeechRecognizer rec;
	private static volatile String state = "idle";   // idle, listening, done, error:<code>, download
	private static volatile String partial = "";
	private static volatile String results = "";     // the engine's guesses, best first, one per line

	/** True when this phone has an on-device recognizer (Android 12 and later). */
	public static boolean available(Activity a) {
		try {
			return Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(a);
		} catch (Throwable e) {
			return false;
		}
	}

	public static String state() { return state; }
	public static String partial() { return partial; }
	public static String results() { return results; }

	/** Starts listening. lang: a BCP 47 tag such as "en-US"; bias: our order words, one per line (Android 13+). */
	public static void start(final Activity a, final String lang, final String bias) {
		state = "listening"; partial = ""; results = "";
		a.runOnUiThread(new Runnable() { public void run() {
			try {
				if (rec == null) {
					rec = SpeechRecognizer.createOnDeviceSpeechRecognizer(a);
					rec.setRecognitionListener(new Listener(a, lang));
				}
				rec.startListening(intent(lang, bias));
			} catch (Throwable e) {
				state = "error:start";
			}
		}});
	}

	/** Stops listening: the final guesses arrive in results() a moment later (state "done"). */
	public static void stop(Activity a) {
		a.runOnUiThread(new Runnable() { public void run() {
			try { if (rec != null) rec.stopListening(); } catch (Throwable e) { state = "error:stop"; }
		}});
	}

	/** Drops what is being heard (the thumb slid off TALK). */
	public static void cancel(Activity a) {
		state = "idle"; partial = ""; results = "";
		a.runOnUiThread(new Runnable() { public void run() {
			try { if (rec != null) rec.cancel(); } catch (Throwable e) { }
		}});
	}

	private static Intent intent(String lang, String bias) {
		Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
		i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
		i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang);
		i.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
		i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5);
		i.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
		if (Build.VERSION.SDK_INT >= 33 && bias != null && !bias.isEmpty()) {
			i.putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, new ArrayList<String>(Arrays.asList(bias.split("\n"))));
		}
		return i;
	}

	private static String join(Bundle b) {
		ArrayList<String> l = b == null ? null : b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
		if (l == null) return "";
		StringBuilder s = new StringBuilder();
		for (String x : l) { if (s.length() > 0) s.append('\n'); s.append(x); }
		return s.toString();
	}

	private static class Listener implements RecognitionListener {
		final Activity a; final String lang;
		Listener(Activity a, String lang) { this.a = a; this.lang = lang; }
		public void onReadyForSpeech(Bundle p) { }
		public void onBeginningOfSpeech() { }
		public void onRmsChanged(float db) { }
		public void onBufferReceived(byte[] b) { }
		public void onEndOfSpeech() { }
		public void onEvent(int t, Bundle p) { }
		public void onPartialResults(Bundle b) {
			String s = join(b);
			if (!s.isEmpty()) partial = s.split("\n")[0];
		}
		public void onResults(Bundle b) {
			results = join(b);
			state = "done";
		}
		public void onError(int code) {
			// 13 = no language pack on the phone yet (Android 13+ can ask the phone to fetch it)
			if (code == 13 && Build.VERSION.SDK_INT >= 33) {
				try {
					rec.triggerModelDownload(intent(lang, ""));
					state = "download";
					return;
				} catch (Throwable e) { }
			}
			state = "error:" + code;
		}
	}
}
