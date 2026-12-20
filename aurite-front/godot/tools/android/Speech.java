package com.godot.game;

import android.app.Activity;
import android.content.ComponentName;
import android.content.pm.ResolveInfo;
import android.provider.Settings;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * Voice orders (Guillaume 2026-12-20: "it should not cost per order", "only native"): the phone's OWN on-device
 * speech recognizer, nothing else. Audio never leaves the phone and no speech model ships with the game.
 * Called from GDScript through JavaClassWrapper (main.gd, talk_*). No callbacks into Godot: the game polls state(),
 * partial() and results() every frame. Every call that touches the recognizer runs on the UI thread.
 * Copied into the gradle build by tools/android/patch_build.py.
 */
public class Speech {
	private static SpeechRecognizer rec;
	private static volatile String state = "idle";   // idle, starting, listening, done, error:<code>, download
	private static volatile float level = 0f;         // mic level 0..1 while listening (proof the mic hears you)
	private static boolean onDevice = false;          // false: the phone's regular recognizer (still the phone's own, free)
	private static volatile String partial = "";
	private static volatile String results = "";     // the engine's guesses, best first, one per line

	/** "device" when this phone has an on-device recognizer (Android 12+), "phone" when it only has its regular
	 *  recognizer (e.g. the Google app's, which may use the network but costs nothing), "" when none. */
	public static String engine(Activity a) {
		try {
			if (Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(a)) return "device";
		} catch (Throwable e) { }
		try {
			if (SpeechRecognizer.isRecognitionAvailable(a)) return "phone";
		} catch (Throwable e) { }
		// Some phones answer "no" above yet have a speech service installed (no default picked): use it by name.
		ComponentName c = service(a);
		return c == null ? "" : "svc:" + c.flattenToShortString();
	}

	/** The first installed speech recognition service, preferring Google's, or null. */
	private static ComponentName service(Activity a) {
		try {
			List<ResolveInfo> l = a.getPackageManager().queryIntentServices(new Intent("android.speech.RecognitionService"), 0);
			ComponentName best = null;
			for (ResolveInfo r : l) {
				if (r.serviceInfo == null) continue;
				ComponentName c = new ComponentName(r.serviceInfo.packageName, r.serviceInfo.name);
				if (best == null || r.serviceInfo.packageName.contains("google")) best = c;
			}
			return best;
		} catch (Throwable e) {
			return null;
		}
	}

	/** One line for the card when voice can't work: what this phone reports, to find out why. */
	public static String diag(Activity a) {
		StringBuilder s = new StringBuilder("Android " + Build.VERSION.RELEASE + " (" + Build.MANUFACTURER + " " + Build.MODEL + ")");
		try { s.append(" · on-device ").append(Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(a)); } catch (Throwable e) { s.append(" · on-device ?"); }
		try { s.append(" · recognizer ").append(SpeechRecognizer.isRecognitionAvailable(a)); } catch (Throwable e) { s.append(" · recognizer ?"); }
		try {
			String d = Settings.Secure.getString(a.getContentResolver(), "voice_recognition_service");
			s.append(" · default ").append(d == null || d.isEmpty() ? "none" : d);
		} catch (Throwable e) { }
		ComponentName c = service(a);
		s.append(" · services ").append(c == null ? "none" : c.flattenToShortString());
		return s.toString();
	}

	public static boolean available(Activity a) { return !engine(a).isEmpty(); }

	/** Mic level 0..1 as text: Godot's JavaClassWrapper reads Java Strings reliably, not every primitive. */
	public static String level() { return Float.toString(level); }

	public static String state() { return state; }
	public static String partial() { return partial; }
	public static String results() { return results; }

	/** Starts listening. lang: a BCP 47 tag such as "en-US"; bias: our order words, one per line (Android 13+). */
	public static void start(final Activity a, final String lang, final String bias) {
		state = "starting"; partial = ""; results = ""; level = 0f;
		a.runOnUiThread(new Runnable() { public void run() {
			try {
				if (rec == null) {
					String e = engine(a);
					onDevice = "device".equals(e);
					if (onDevice) rec = SpeechRecognizer.createOnDeviceSpeechRecognizer(a);
					else if (e.startsWith("svc:")) rec = SpeechRecognizer.createSpeechRecognizer(a, ComponentName.unflattenFromString(e.substring(4)));
					else rec = SpeechRecognizer.createSpeechRecognizer(a);
					rec.setRecognitionListener(new Listener(a, lang));
				}
				rec.cancel();   // a session still open from the last order makes the next start fail (busy)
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
		// hold-to-talk: don't stop at the first short pause (some engines ignore these)
		i.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L);
		i.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L);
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
		public void onReadyForSpeech(Bundle p) { if (state.equals("starting")) state = "listening"; }
		public void onBeginningOfSpeech() { }
		public void onRmsChanged(float db) { level = Math.max(0f, Math.min(1f, (db + 2f) / 12f)); }
		public void onBufferReceived(byte[] b) { }
		public void onEndOfSpeech() { }
		public void onEvent(int t, Bundle p) { }
		public void onPartialResults(Bundle b) {
			String s = join(b);
			if (!s.isEmpty()) partial = s.split("\n")[0];
		}
		public void onResults(Bundle b) {
			results = join(b);
			if (results.isEmpty()) results = partial;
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
