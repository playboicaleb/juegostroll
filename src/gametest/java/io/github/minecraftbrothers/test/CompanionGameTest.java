package io.github.minecraftbrothers.test;

import io.github.minecraftbrothers.Brother;
import io.github.minecraftbrothers.BrothersManager;
import io.github.minecraftbrothers.MinecraftBrothers;
import io.github.minecraftbrothers.client.MinecraftBrothersClient;
import io.github.minecraftbrothers.client.PhoneScreen;
import java.util.Set;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestServerContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.entity.EntityTypes;
import net.minecraft.world.entity.animal.cow.Cow;
import net.minecraft.world.entity.item.ItemEntity;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.Items;
import net.minecraft.world.phys.Vec3;

/** Telefono, alejarse al cambiar, venir al llamarlo y pelear juntos. */
public final class CompanionGameTest implements FabricClientGameTest {
	private Cow cow;

	@Override
	public void runTest(ClientGameTestContext context) {
		BrothersManager.brainPaused = false;
		try (TestSingleplayerContext world = context.worldBuilder().adjustSettings(creator -> creator.setAllowCommands(true)).create()) {
			TestServerContext server = world.getServer();
			settled(server, Brother.ONE);
			server.runCommand("gamemode survival @a");
			server.runCommand("difficulty easy");
			world.getConnection().waitForChunksRender();

			openPhone(context);
			context.waitTicks(3);
			context.takeScreenshot("telefono-menu");
			context.runOnClient(client -> ((PhoneScreen) client.gui.screen()).switchBrother());
			settled(server, Brother.TWO);
			passed("la flecha arriba abre el telefono y el boton azul cambia de hermano");

			// Deja objetos en la zona: no debe recogerlos.
			server.runOnServer(s -> {
				ServerPlayer one = body(Brother.ONE);
				one.getInventory().clearContent();
				ItemEntity item = new ItemEntity(one.level(), one.getX(), one.getY(), one.getZ(), new ItemStack(Items.DIAMOND, 3));
				item.setNoPickUpDelay();
				one.level().addFreshEntity(item);
			});
			server.waitFor(s -> distance() > 30, 20 * 90);
			Vec3 zone = server.computeOnServer(s -> body(Brother.ONE).position());
			context.waitTicks(20 * 20);
			server.runOnServer(s -> {
				ServerPlayer one = body(Brother.ONE);
				check(one.position().distanceTo(zone) < 30, "Se fue demasiado lejos de su zona");
				check(distance() > 15, "Volvio sin que lo llamaran");
				check(one.getInventory().isEmpty(), "Recogio objetos");
				check(one.getFoodData().getFoodLevel() == 20, "Perdio hambre paseando");
			});
			passed("al cambiar se aleja caminando, se queda por alla y no toca su inventario");

			server.runOnServer(s -> body(Brother.ONE).teleportTo(s.overworld(), body(Brother.TWO).getX() + 60, body(Brother.TWO).getY(), body(Brother.TWO).getZ(), Set.of(), 0, 0, true));
			context.waitTicks(20);
			openPhone(context);
			context.runOnClient(client -> ((PhoneScreen) client.gui.screen()).call());
			server.waitFor(s -> distance() < 5 && !MinecraftBrothers.manager().isArriving(body(Brother.ONE)), 20 * 45);
			passed("al llamarlo desde 60 bloques aparece cerca y llega a tu lado");

			// Lo acompana andando cuando el humano se aleja un poco.
			server.runOnServer(s -> body(Brother.TWO).teleportTo(s.overworld(), body(Brother.TWO).getX() - 20, body(Brother.TWO).getY(), body(Brother.TWO).getZ(), Set.of(), 0, 0, true));
			int ticks = server.waitFor(s -> distance() < 5, 20 * 9);
			check(ticks > 30, "No vino caminando");
			passed("te sigue caminando");
			context.waitTicks(20);

			server.runOnServer(s -> {
				ServerPlayer two = body(Brother.TWO);
				ServerLevel level = two.level();
				this.cow = new Cow(EntityTypes.COW, level);
				this.cow.snapTo(two.getX() + 2, two.getY(), two.getZ(), 0, 0);
				level.addFreshEntity(this.cow);
				two.attack(this.cow);
			});
			server.waitFor(s -> this.cow.getLastHurtByMob() == body(Brother.ONE) || !this.cow.isAlive(), 20 * 20);
			server.runOnServer(s -> check(this.cow.getLastHurtByMob() == body(Brother.ONE), "El hermano no ataco al mismo objetivo"));
			context.takeScreenshot("companeros-menu");
			passed("ataca lo que tu atacas");

			context.runOnClient(client -> {
				check(client.player.getDisplayName().getString().equals("Kareem"), "Nombre del controlado: " + client.player.getDisplayName().getString());
				var others = client.level.players().stream().filter(player -> player != client.player).map(player -> player.getDisplayName().getString()).toList();
				check(others.equals(java.util.List.of("Malik")), "Nombre del otro: " + others);
			});
			openPhone(context);
			context.waitTicks(3);
			context.takeScreenshot("despedir-menu");
			context.runOnClient(client -> {
				PhoneScreen phone = (PhoneScreen) client.gui.screen();
				check(phone.offersGoodbye(), "El telefono no ofrece despedirlo");
				phone.call();
			});
			server.waitFor(s -> !MinecraftBrothers.manager().isCompanion() && distance() > 20, 20 * 60);
			passed("se llaman Malik y Kareem, y la X lo despide");

			server.runOnServer(s -> body(Brother.TWO).setGameMode(net.minecraft.world.level.GameType.CREATIVE));
			context.waitTicks(10);
			server.runOnServer(s -> {
				check(body(Brother.ONE).isCreative(), "No comparten el modo creativo");
				ServerPlayer two = body(Brother.TWO);
				two.teleportTo(s.overworld(), two.getX(), two.getY() + 40, two.getZ(), Set.of(), 0, 0, true);
				two.getAbilities().flying = true;
				two.onUpdateAbilities();
			});
			context.waitTicks(20);
			server.runOnServer(s -> {
				check(body(Brother.TWO).getAbilities().flying, "El humano no quedo volando");
				MinecraftBrothers.manager().toggleCall();
			});
			server.waitFor(s -> distance() < 5, 20 * 20);
			server.runOnServer(s -> check(body(Brother.ONE).getAbilities().flying && body(Brother.ONE).getY() > -40, "No esta volando"));
			context.takeScreenshot("volando-menu");
			server.runOnServer(s -> MinecraftBrothers.manager().toggleCall());
			server.waitFor(s -> body(Brother.ONE).onGround() && !body(Brother.ONE).getAbilities().flying, 20 * 20);
			passed("en creativo vuela contigo y aterriza al despedirlo");

			// El comando siempre se aplica a la cuenta, aunque se controle al otro hermano.
			for (String mode : new String[] {"survival", "creative", "survival"}) {
				context.runOnClient(client -> client.player.connection.sendCommand("gamemode " + mode));
				context.waitTicks(20);
				server.runOnServer(s -> {
					for (Brother brother : Brother.values()) {
						String actual = body(brother).gameMode.getGameModeForPlayer().getName();
						check(actual.equals(mode), brother + " quedo en " + actual + " tras pedir " + mode);
					}
				});
			}
			server.runOnServer(s -> {
				for (Brother brother : Brother.values()) {
					ServerPlayer attacker = body(brother);
					ServerPlayer victim = body(brother.other());
					victim.setHealth(20);
					attacker.attack(victim);
					victim.hurtServer(s.overworld(), s.overworld().damageSources().playerAttack(attacker), 6);
					check(victim.getHealth() == 20, brother + " pudo pegar a su hermano");
				}
				ServerPlayer one = body(Brother.ONE);
				one.hurtServer(s.overworld(), s.overworld().damageSources().generic(), 3);
				check(one.getHealth() < 20, "Un hermano dejo de recibir dano normal");
			});
			passed("comparten el modo de juego y no pueden pegarse");
		}
	}

	private static void openPhone(ClientGameTestContext context) {
		context.waitFor(client -> client.gui.screen() == null, 20 * 30);
		context.getInput().pressKey(MinecraftBrothersClient.PHONE);
		context.waitForScreen(PhoneScreen.class);
	}

	private static double distance() {
		return body(Brother.ONE).position().distanceTo(body(Brother.TWO).position());
	}

	private static ServerPlayer body(Brother brother) {
		return MinecraftBrothers.manager().body(brother);
	}

	private static void settled(TestServerContext server, Brother target) {
		server.waitFor(s -> {
			BrothersManager manager = MinecraftBrothers.manager();
			return manager != null && manager.isSettled() && manager.controlled() == target;
		}, 20 * 60);
	}

	private static void check(boolean condition, String message) {
		if (!condition) {
			throw new AssertionError(message);
		}
	}

	private static void passed(String what) {
		MinecraftBrothers.LOGGER.info("[COMPANERO SUPERADO] {}", what);
	}
}
