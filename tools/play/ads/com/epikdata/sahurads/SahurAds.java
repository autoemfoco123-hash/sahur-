package com.epikdata.sahurads;

// Rewarded ads for sahur's Google Play build (Godot 3 Android plugin, v1).
// Only rewarded ads, only when the player asks for one from the main menu (scripts/ads.gd).
// Consent first: Google's User Messaging Platform shows the EU / UK form where the law needs it.
// tools/play/build_play.sh copies this into the gradle build with the AdMob dependencies.

import android.app.Activity;
import android.util.Log;

import androidx.annotation.NonNull;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;

import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;

public class SahurAds extends GodotPlugin {
	private static final String TAG = "SahurAds";
	private RewardedAd ad = null;
	private String unitId = "";
	private boolean loading = false;
	private final AtomicBoolean started = new AtomicBoolean(false);
	private ConsentInformation consent = null;

	public SahurAds(Godot godot) {
		super(godot);
	}

	@NonNull
	@Override
	public String getPluginName() {
		return "SahurAds";
	}

	@NonNull
	@Override
	public List<String> getPluginMethods() {
		return Arrays.asList("init", "load_ad", "show_ad", "is_loaded", "privacy_required", "show_privacy");
	}

	@NonNull
	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("loaded"));
		s.add(new SignalInfo("failed_to_load", String.class));
		s.add(new SignalInfo("rewarded", String.class, Integer.class));
		s.add(new SignalInfo("closed"));
		s.add(new SignalInfo("show_failed", String.class));
		return s;
	}

	// signals go back on the engine's thread
	private void emit(final String name, final Object... args) {
		runOnRenderThread(new Runnable() {
			@Override
			public void run() {
				emitSignal(name, args);
			}
		});
	}

	public void init(final String unit, final boolean debug) {
		unitId = unit;
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				consent = UserMessagingPlatform.getConsentInformation(a);
				ConsentRequestParameters params = new ConsentRequestParameters.Builder().build();
				consent.requestConsentInfoUpdate(a, params,
					new ConsentInformation.OnConsentInfoUpdateSuccessListener() {
						@Override
						public void onConsentInfoUpdateSuccess() {
							UserMessagingPlatform.loadAndShowConsentFormIfRequired(a, formError -> start());
						}
					},
					new ConsentInformation.OnConsentInfoUpdateFailureListener() {
						@Override
						public void onConsentInfoUpdateFailure(@NonNull com.google.android.ump.FormError e) {
							Log.w(TAG, "consent info: " + e.getMessage());
							start();
						}
					});
				// consent given on an earlier launch: no need to wait for the update
				if (consent.canRequestAds()) {
					start();
				}
			}
		});
	}

	private void start() {
		final Activity a = getActivity();
		if (a == null || (consent != null && !consent.canRequestAds())) {
			emit("failed_to_load", "no consent for ads");
			return;
		}
		if (started.getAndSet(true)) {
			return;
		}
		new Thread(new Runnable() {
			@Override
			public void run() {
				MobileAds.initialize(a, status -> load_ad());
			}
		}).start();
	}

	public void load_ad() {
		final Activity a = getActivity();
		if (a == null || !started.get()) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				if (loading || ad != null) {
					if (ad != null) {
						emit("loaded");
					}
					return;
				}
				loading = true;
				RewardedAd.load(a, unitId, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
					@Override
					public void onAdLoaded(@NonNull RewardedAd r) {
						ad = r;
						loading = false;
						emit("loaded");
					}

					@Override
					public void onAdFailedToLoad(@NonNull LoadAdError e) {
						ad = null;
						loading = false;
						emit("failed_to_load", e.getMessage());
					}
				});
			}
		});
	}

	public boolean is_loaded() {
		return ad != null;
	}

	public void show_ad() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				if (ad == null) {
					emit("show_failed", "no ad loaded");
					return;
				}
				final RewardedAd r = ad;
				ad = null;
				r.setFullScreenContentCallback(new FullScreenContentCallback() {
					@Override
					public void onAdDismissedFullScreenContent() {
						emit("closed");
					}

					@Override
					public void onAdFailedToShowFullScreenContent(@NonNull AdError e) {
						emit("show_failed", e.getMessage());
					}
				});
				r.show(a, item -> emit("rewarded", item.getType(), Integer.valueOf(item.getAmount())));
			}
		});
	}

	public boolean privacy_required() {
		return consent != null && consent.getPrivacyOptionsRequirementStatus() == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
	}

	public void show_privacy() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(new Runnable() {
			@Override
			public void run() {
				UserMessagingPlatform.showPrivacyOptionsForm(a, formError -> { });
			}
		});
	}
}
