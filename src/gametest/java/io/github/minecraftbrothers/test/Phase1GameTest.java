package io.github.minecraftbrothers.test;

import carpet.fakes.ServerPlayerInterface;
import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import java.util.Set;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestServerContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.fabricmc.fabric.api.client.gametest.v1.world.TestWorldSave;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.entity.player.Inventory;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.Items;
import net.minecraft.world.phys.Vec3;

/** Prueba de la fase 1 dentro del cliente real, con un mundo local. */
public final class Phase1GameTest implements FabricClientGameTest {
	private static final int SWITCHES = 50;
	private static final int DISTANCE = 400;
	private static final int TIMEOUT = 20 * 60;

	@Override
	public void runTest(ClientGameTestContext context) {
		// Aqui se comprueba el control: el comportamiento tiene su propia prueba.
		BrothersManager.brainPaused = true;
		TestWorldSave save;
		String[] before = new String[2];

		try (TestSingleplayerContext world = context.worldBuilder().create()) {
			save = world.getWorldSave();
			TestServerContext server = world.getServer();
			waitSettled(server, Brother.ONE);
			prepare(context, server);

			switchManyTimes(context, server);
			passed(SWITCHES + " cambios a " + DISTANCE + " bloques sin perder ni duplicar objetos");

			switchTo(context, server, Brother.TWO);
			checkAutonomy(context, server, Brother.ONE);
			switchTo(context, server, Brother.ONE);
			checkAutonomy(context, server, Brother.TWO);
			passed("cualquiera de los dos cuerpos se mueve solo cuando esta inactivo");

			checkOrdersDoNotSurvive(context, server);
			passed("las ordenes de la IA no siguen al cuerpo que toma el humano");

			checkRescue(context, server, Brother.ONE);
			checkRescue(context, server, Brother.TWO);
			switchTo(context, server, Brother.TWO);
			checkRescue(context, server, Brother.ONE);
			checkRescue(context, server, Brother.TWO);
			context.runOnClient(client -> client.options.setCameraType(net.minecraft.client.CameraType.THIRD_PERSON_FRONT));
			context.waitTicks(10);
			context.takeScreenshot("skin-en-el-mundo");
			context.runOnClient(client -> {
				var expected = io.github.minecraftbrothers.client.BrotherSkins.get(Brother.TWO);
				check(expected != null && client.player.getSkin() == expected, "El hermano controlado no usa su skin");
			});
			passed("ningun hermano desaparece ni pierde objetos al morir");

			// Se cierra el mundo controlando a TWO, separados y con salud incompleta.
			place(server, Brother.ONE, 0);
			place(server, Brother.TWO, DISTANCE);
			context.waitTicks(40);
			server.runOnServer(s -> {
				vitals(body(Brother.ONE), 14, 15);
				vitals(body(Brother.TWO), 9, 12);
			});
			for (Brother brother : Brother.values()) {
				before[brother.ordinal()] = server.computeOnServer(s -> snapshot(body(brother)));
			}
			context.takeScreenshot("fase1-antes-de-cerrar");
		}

		try (TestSingleplayerContext world = save.open()) {
			TestServerContext server = world.getServer();
			waitSettled(server, Brother.TWO);
			for (Brother brother : Brother.values()) {
				String after = server.computeOnServer(s -> snapshot(body(brother)));
				check(before[brother.ordinal()].equals(after),
						brother + " cambio al reabrir.\nAntes:   " + before[brother.ordinal()] + "\nDespues: " + after);
			}
			checkClientMatches(context, server, Brother.TWO);
			context.takeScreenshot("fase1-despues-de-abrir");
			passed("inventario, salud, hambre, experiencia y posicion se conservan al reabrir");
		}
	}

	private static void prepare(ClientGameTestContext context, TestServerContext server) {
		server.runCommand("gamemode survival @a");
		server.runCommand("difficulty easy");
		place(server, Brother.ONE, 0);
		place(server, Brother.TWO, DISTANCE);
		server.runOnServer(s -> {
			ServerPlayer one = body(Brother.ONE);
			ServerPlayer two = body(Brother.TWO);
			one.getInventory().clearContent();
			two.getInventory().clearContent();
			one.getInventory().setItem(0, new ItemStack(Items.DIAMOND, 17));
			one.getInventory().setItem(20, new ItemStack(Items.IRON_PICKAXE));
			two.getInventory().setItem(0, new ItemStack(Items.EMERALD, 23));
			two.getInventory().setItem(30, new ItemStack(Items.BREAD, 5));
			one.setExperienceLevels(3);
			two.setExperienceLevels(7);
			vitals(one, 14, 15);
			vitals(two, 9, 12);
		});
		context.waitTicks(40);
	}

	private static void switchManyTimes(ClientGameTestContext context, TestServerContext server) {
		String one = server.computeOnServer(s -> snapshot(body(Brother.ONE)));
		String two = server.computeOnServer(s -> snapshot(body(Brother.TWO)));
		Brother target = Brother.ONE;
		for (int i = 1; i <= SWITCHES; i++) {
			target = target.other();
			switchTo(context, server, target);
			checkClientMatches(context, server, target);
			int step = i;
			server.runOnServer(s -> {
				check(s.getPlayerList().getPlayers().size() == 2, "Cambio " + step + ": no hay exactamente dos personajes");
				checkEqual(one, snapshot(body(Brother.ONE)), "Cambio " + step + ", ONE");
				checkEqual(two, snapshot(body(Brother.TWO)), "Cambio " + step + ", TWO");
			});
		}
	}

	/** El cliente debe ver la posicion y el inventario del cuerpo que controla. */
	private static void checkClientMatches(ClientGameTestContext context, TestServerContext server, Brother brother) {
		Vec3 expected = server.computeOnServer(s -> body(brother).position());
		String items = server.computeOnServer(s -> items(body(brother).getInventory()));
		context.waitFor(client -> client.player != null && client.player.position().distanceTo(expected) < 1.5
				&& items(client.player.getInventory()).equals(items), TIMEOUT);
	}

	private static void checkAutonomy(ClientGameTestContext context, TestServerContext server, Brother idle) {
		Vec3 idleStart = server.computeOnServer(s -> body(idle).position());
		Vec3 humanStart = server.computeOnServer(s -> body(idle.other()).position());
		server.runOnServer(s -> {
			ServerPlayer body = MinecraftBrothers.manager().autonomousBody();
			check(body == body(idle), "La IA recibio el cuerpo equivocado");
			((ServerPlayerInterface) body).getActionPack().setForward(1);
		});
		context.waitTicks(60);
		Vec3 idleEnd = server.computeOnServer(s -> body(idle).position());
		Vec3 humanEnd = server.computeOnServer(s -> body(idle.other()).position());
		check(idleEnd.distanceTo(idleStart) > 3, idle + " no camino solo: " + idleStart + " -> " + idleEnd);
		check(humanEnd.distanceTo(humanStart) < 0.1, "El cuerpo del humano (" + idle.other() + ") se movio solo: " + humanStart + " -> " + humanEnd);
	}

	private static void checkOrdersDoNotSurvive(ClientGameTestContext context, TestServerContext server) {
		// TWO sigue caminando por orden de checkAutonomy.
		for (Brother target : new Brother[] {Brother.TWO, Brother.ONE}) {
			switchTo(context, server, target);
			context.waitTicks(10);
			Vec3 start = server.computeOnServer(s -> body(target).position());
			context.waitTicks(40);
			Vec3 end = server.computeOnServer(s -> body(target).position());
			check(end.distanceTo(start) < 0.1, "La IA siguio moviendo a " + target + ": " + start + " -> " + end);
			server.runOnServer(s -> ((ServerPlayerInterface) body(target.other())).getActionPack().setForward(1));
			context.waitTicks(10);
		}
		server.runOnServer(s -> ((ServerPlayerInterface) body(Brother.TWO)).getActionPack().stopAll());
	}

	private static void checkRescue(ClientGameTestContext context, TestServerContext server, Brother brother) {
		String items = server.computeOnServer(s -> items(body(brother).getInventory()));
		server.runOnServer(s -> {
			ServerPlayer body = body(brother);
			body.hurtServer(body.level(), body.level().damageSources().genericKill(), Float.MAX_VALUE);
		});
		context.waitTicks(40);
		server.runOnServer(s -> {
			ServerPlayer body = body(brother);
			check(body != null && body.isAlive(), brother + " no sobrevivio");
			check(body.getHealth() == body.getMaxHealth(), brother + " no recupero la salud");
			checkEqual(items, items(body.getInventory()), "Objetos de " + brother + " tras morir");
			check(MinecraftBrothers.manager().isSettled(), "El control quedo a medias tras morir " + brother);
		});
	}

	private static void switchTo(ClientGameTestContext context, TestServerContext server, Brother target) {
		server.runOnServer(s -> {
			BrothersManager manager = MinecraftBrothers.manager();
			if (manager.controlled() != target) {
				check(manager.requestSwitch(), "El cambio fue rechazado");
			}
		});
		waitSettled(server, target);
	}

	private static void waitSettled(TestServerContext server, Brother target) {
		server.waitFor(s -> {
			BrothersManager manager = MinecraftBrothers.manager();
			return manager != null && manager.isSettled() && manager.controlled() == target;
		}, TIMEOUT);
	}

	private static void place(TestServerContext server, Brother brother, int x) {
		server.runOnServer(s -> {
			ServerPlayer body = body(brother);
			int y = s.overworld().getChunk(x >> 4, 0).getHeight(net.minecraft.world.level.levelgen.Heightmap.Types.MOTION_BLOCKING, x & 15, 0) + 1;
			body.teleportTo(s.overworld(), x + 0.5, y, 0.5, Set.of(), 0, 0, true);
		});
	}

	private static void vitals(ServerPlayer player, float health, int food) {
		player.setHealth(health);
		player.getFoodData().setFoodLevel(food);
	}

	private static ServerPlayer body(Brother brother) {
		return MinecraftBrothers.manager().body(brother);
	}

	private static String snapshot(ServerPlayer player) {
		Vec3 p = player.position();
		return String.format(java.util.Locale.ROOT, "%s pos=%.1f,%.1f,%.1f %s salud=%.1f hambre=%d nivel=%d %s",
				player.getUUID(), p.x, p.y, p.z, player.level().dimension(), player.getHealth(),
				player.getFoodData().getFoodLevel(), player.experienceLevel, items(player.getInventory()));
	}

	private static String items(Inventory inventory) {
		StringBuilder text = new StringBuilder();
		for (int slot = 0; slot < inventory.getContainerSize(); slot++) {
			ItemStack stack = inventory.getItem(slot);
			if (!stack.isEmpty()) {
				text.append(slot).append('=').append(stack).append(';');
			}
		}
		return text.toString();
	}

	private static void checkEqual(String expected, String actual, String what) {
		check(expected.equals(actual), what + ".\nEsperado: " + expected + "\nActual:   " + actual);
	}

	private static void check(boolean condition, String message) {
		if (!condition) {
			throw new AssertionError(message);
		}
	}

	private static void passed(String what) {
		MinecraftBrothers.LOGGER.info("[FASE 1 SUPERADA] {}", what);
	}
}
