package io.github.minecraftbrothers.test;

import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import io.github.minecraftbrothers.client.ButtonHints;
import java.util.Set;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestServerContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.minecraft.core.BlockPos;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.ClipContext;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.phys.HitResult;
import net.minecraft.world.phys.Vec3;

/** Llegada natural en llano, dentro de una casa y en una cueva cerrada; y ayudas de botones. */
public final class ArrivalGameTest implements FabricClientGameTest {
	private Vec3 last;
	private boolean appeared;

	@Override
	public void runTest(ClientGameTestContext context) {
		BrothersManager.brainPaused = false;
		try (TestSingleplayerContext world = context.worldBuilder().create()) {
			TestServerContext server = world.getServer();
			server.waitFor(s -> MinecraftBrothers.manager() != null && MinecraftBrothers.manager().isSettled(), 20 * 60);
			check(server.computeOnServer(s -> s.getWorldData().getDifficulty() == Difficulty.EASY || s.getWorldData().getDifficulty() == Difficulty.PEACEFUL), "La dificultad no es facil");
			server.runCommand("gamemode survival @a");
			server.runCommand("time set midnight");
			context.waitTicks(20);

			hints(context, server);

			this.arrive(context, server, 0, 0);
			passed("en campo abierto aparece fuera de la vista y llega caminando");

			// Casa de tablas con puerta de madera; el humano dentro.
			server.runCommand("fill 97 -61 -3 103 -56 3 minecraft:oak_planks hollow");
			server.runCommand("setblock 97 -60 0 minecraft:oak_door[facing=west,half=lower]");
			server.runCommand("setblock 97 -59 0 minecraft:oak_door[facing=west,half=upper]");
			this.arrive(context, server, 100, 0);
			check(server.computeOnServer(s -> count(s.overworld(), 97, 103, -61, -56, -3, 3, Blocks.OAK_PLANKS)) == planks(), "Rompio la casa");
			passed("entra en una casa por la puerta sin romperla");

			// Cueva cerrada: roca maciza, el humano en un hueco y un cofre en la pared.
			server.runCommand("fill 180 -60 -20 220 -48 20 minecraft:stone");
			server.runCommand("fill 199 -56 -1 201 -54 1 minecraft:air");
			server.runCommand("setblock 202 -56 0 minecraft:chest");
			int before = server.computeOnServer(s -> count(s.overworld(), 180, 220, -60, -48, -20, 20, Blocks.STONE));
			this.arrive(context, server, 200, -56 + 60);
			int after = server.computeOnServer(s -> count(s.overworld(), 180, 220, -60, -48, -20, 20, Blocks.STONE));
			check(after < before - 10, "No abrio un tunel");
			check(server.computeOnServer(s -> s.overworld().getBlockState(new BlockPos(202, -56, 0)).is(Blocks.CHEST)), "Rompio el cofre");
			context.takeScreenshot("tunel-hint");
			passed("en una cueva cerrada llega por un tunel de " + (before - after) + " bloques sin tocar el cofre");
		}
	}

	private void arrive(ClientGameTestContext context, TestServerContext server, int x, int height) {
		server.runOnServer(s -> {
			ServerPlayer human = body(Brother.ONE);
			ServerPlayer free = body(Brother.TWO);
			human.teleportTo(s.overworld(), x + 0.5, -60 + height, 0.5, Set.of(), 0, 0, true);
			free.teleportTo(s.overworld(), x + 0.5, -60, 80.5, Set.of(), 0, 0, true);
			if (MinecraftBrothers.manager().isCompanion()) {
				check(MinecraftBrothers.manager().toggleCall(), "No se pudo llamar");
			}
		});
		context.waitTicks(20);
		server.runOnServer(s -> {
			if (!MinecraftBrothers.manager().isArriving(body(Brother.TWO))) {
				MinecraftBrothers.manager().toggleCall();
			}
			this.last = body(Brother.TWO).position();
			this.appeared = false;
		});
		int ticks = server.waitFor(s -> {
			ServerPlayer human = body(Brother.ONE);
			ServerPlayer free = body(Brother.TWO);
			Vec3 now = free.position();
			if (now.distanceTo(this.last) > 8) {
				check(!this.appeared, "Aparecio mas de una vez");
				this.appeared = true;
				check(now.distanceTo(human.position()) > 10, "Aparecio encima del humano: " + now);
				Vec3 to = now.add(0, 1, 0);
				boolean behind = human.getLookAngle().dot(to.subtract(human.getEyePosition()).normalize()) < 0;
				boolean covered = s.overworld().clip(new ClipContext(human.getEyePosition(), to, ClipContext.Block.VISUAL, ClipContext.Fluid.NONE, human)).getType() != HitResult.Type.MISS;
				check(behind || covered, "Se le vio aparecer en " + now);
				free.hurtServer(s.overworld(), s.overworld().damageSources().generic(), 5);
				check(free.getHealth() == free.getMaxHealth(), "Recibio dano mientras venia");
			}
			this.last = now;
			return this.appeared && now.distanceTo(human.position()) < 4.5 && !MinecraftBrothers.manager().isArriving(free);
		}, 20 * 45);
		MinecraftBrothers.LOGGER.info("Llegada en {} s", ticks / 20.0);
	}

	private static void hints(ClientGameTestContext context, TestServerContext server) {
		server.runCommand("setblock 2 -60 2 minecraft:chest");
		server.runCommand("give @p minecraft:bread 3");
		server.runOnServer(s -> body(Brother.ONE).getFoodData().setFoodLevel(10));
		context.getInput().lookAt(new BlockPos(2, -60, 2));
		context.waitTicks(10);
		check(context.computeOnClient(client -> ButtonHints.visible()).equals(java.util.List.of("break", "open", "phone")), "Ayudas del cofre incorrectas");
		context.takeScreenshot("hint-cofre");
		context.getInput().lookAt(0, -80);
		context.waitTicks(10);
		java.util.List<String> sky = context.computeOnClient(client -> ButtonHints.visible());
		check(sky.equals(java.util.List.of("eat", "phone")), "Ayudas de comer incorrectas: " + sky);
		context.takeScreenshot("hint-comer");
		server.runCommand("clear @a");
		server.runCommand("setblock 2 -60 2 minecraft:air");
		passed("las ayudas muestran romper, abrir y comer cuando toca");
	}

	private static int planks() {
		// 7x6x7 hueca: 294 - 5x4x5 interiores - 2 de la puerta.
		return 294 - 100 - 2;
	}

	private static int count(net.minecraft.server.level.ServerLevel level, int x1, int x2, int y1, int y2, int z1, int z2, net.minecraft.world.level.block.Block block) {
		int total = 0;
		for (BlockPos pos : BlockPos.betweenClosed(x1, y1, z1, x2, y2, z2)) {
			if (level.getBlockState(pos).is(block)) {
				total++;
			}
		}
		return total;
	}

	private static ServerPlayer body(Brother brother) {
		return MinecraftBrothers.manager().body(brother);
	}

	private static void check(boolean condition, String message) {
		if (!condition) {
			throw new AssertionError(message);
		}
	}

	private static void passed(String what) {
		MinecraftBrothers.LOGGER.info("[LLEGADA SUPERADA] {}", what);
	}
}
