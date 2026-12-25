package io.github.minecraftbrothers.client;

import net.minecraft.client.Minecraft;
import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.sounds.SoundEvents;

/** Tono propio hecho con bloques musicales. */
final class PhoneSounds {
	/** Semitonos desde fa sostenido; -1 es silencio. */
	private static final int[] RING = {8, 15, 12, -1, 8, 15, 12, -1, -1, 17, 20};
	private static final int TICKS_PER_NOTE = 3;
	private static int tick = RING.length * TICKS_PER_NOTE;

	private PhoneSounds() {
	}

	static void ring() {
		tick = 0;
	}

	static void tick(Minecraft client) {
		if (tick >= RING.length * TICKS_PER_NOTE) {
			return;
		}
		if (tick % TICKS_PER_NOTE == 0 && RING[tick / TICKS_PER_NOTE] >= 0) {
			float pitch = (float) Math.pow(2, (RING[tick / TICKS_PER_NOTE] - 12) / 12.0);
			client.getSoundManager().play(SimpleSoundInstance.forUI(SoundEvents.NOTE_BLOCK_CHIME.value(), pitch, 1));
		}
		tick++;
	}
}
