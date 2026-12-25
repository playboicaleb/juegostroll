package io.github.minecraftbrothers;

import carpet.fakes.ServerPlayerInterface;
import carpet.helpers.EntityPlayerActionPack;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.util.Mth;
import net.minecraft.util.RandomSource;
import net.minecraft.world.InteractionHand;
import net.minecraft.world.entity.EntityTypes;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.ai.attributes.Attributes;
import net.minecraft.world.entity.monster.zombie.Zombie;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.item.component.SwingAnimation;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.level.pathfinder.Path;
import net.minecraft.world.phys.Vec3;
import org.jspecify.annotations.Nullable;

/**
 * Comportamiento basico del hermano que no controla el humano. Al dejarlo se aleja y pasea por su zona;
 * si lo llaman, acompana al humano y ataca lo mismo que el. No usa ni cambia el inventario.
 */
final class BrotherBrain {
	enum Mode { HANG_OUT, COMPANION }

	private static final double FAR_ENOUGH = 32;
	private static final double ARRIVAL_DISTANCE = 24;
	private static final int LEAVE_TICKS = 20 * 90;
	private static final int WANDER_RADIUS = 10;
	private static final int PATH_RANGE = 32;
	private static final int REPATH_TICKS = 20;
	private static final int STUCK_TICKS = 20 * 10;
	/** Acompanando reacciona antes: a los 3 segundos sin avanzar empieza a picar. */
	private static final int TRAPPED_TICKS = 20 * 3;
	static final double TOO_FAR = 40;
	private static final int ATTACK_MEMORY_TICKS = 20 * 10;
	private static final double ATTACK_REACH = 2.8;

	private volatile Mode mode = Mode.HANG_OUT;
	private @Nullable Arrival arrival;
	private @Nullable ServerPlayer body;
	private Vec3 anchor = Vec3.ZERO;
	private int leaveTicks;
	private int restTicks;
	private @Nullable Path path;
	private int pathIndex;
	private int repathTicks;
	private Vec3 progressPosition = Vec3.ZERO;
	private int stuckTicks;

	Mode mode() {
		return this.mode;
	}

	/** Telefono: lo llama o, si ya acompana, lo despide y se va por su lado. */
	void toggleCall(ServerPlayer current, ServerPlayer human) {
		this.forgetPath();
		this.resetProgress(current);
		this.restTicks = 0;
		if (this.mode == Mode.COMPANION) {
			this.onSwitch();
			return;
		}
		this.mode = Mode.COMPANION;
		this.leaveTicks = 0;
		if (current.level() != human.level() || current.distanceTo(human) > ARRIVAL_DISTANCE) {
			this.comeFromAfar(current, human);
		}
	}

	private void comeFromAfar(ServerPlayer me, ServerPlayer human) {
		if (!(canFly(me) && human.getAbilities().flying && appearInTheAir(me, human))) {
			this.arrival = new Arrival(this, true);
		}
	}

	/** Mientras viene no recibe dano. */
	boolean isArriving() {
		return this.arrival != null;
	}

	/** El humano acaba de soltar un cuerpo: su dueno se aleja caminando y sigue con lo suyo. */
	void onSwitch() {
		this.mode = Mode.HANG_OUT;
		this.leaveTicks = LEAVE_TICKS;
		this.arrival = null;
	}

	void tick(ServerPlayer current, ServerPlayer human) {
		if (this.body != current) {
			this.body = current;
			this.anchor = current.position();
			this.restTicks = 20;
			this.forgetPath();
			this.resetProgress(current);
		}
		if (this.repathTicks > 0) {
			this.repathTicks--;
		}
		if (current.isSleeping() || current.isPassenger()) {
			return;
		}
		if (current.isInWater()) {
			jump(current);
		}
		if (this.arrival != null) {
			Arrival.Result result = this.arrival.tick(current, human);
			if (result != Arrival.Result.WORKING) {
				if (result == Arrival.Result.FAILED) {
					teleportNear(current, human);
				}
				this.arrival = null;
				this.forgetPath();
				this.resetProgress(current);
			}
			return;
		}
		LivingEntity target = this.target(current, human);
		if (target != null) {
			this.fight(current, target);
		} else if (this.mode == Mode.COMPANION) {
			this.follow(current, human);
		} else {
			this.hangOut(current, human);
		}
	}

	// ---------------------------------------------------------------- acompanar

	private void follow(ServerPlayer me, ServerPlayer human) {
		if (me.level() != human.level() || me.distanceTo(human) > TOO_FAR) {
			this.comeFromAfar(me, human);
			return;
		}
		if (canFly(me) && this.fly(me, human)) {
			return;
		}
		double distance = me.position().distanceTo(human.position());
		if (distance < 4) {
			this.stop(me);
			this.forgetPath();
			this.resetProgress(me);
			lookToward(me, human.getEyePosition());
			return;
		}
		this.walkTo(me, human.position(), distance > 8);
		if (this.isStuck(me) || this.stuckTicks > TRAPPED_TICKS) {
			this.arrival = new Arrival(this, false);
			this.resetProgress(me);
		}
	}

	private @Nullable LivingEntity target(ServerPlayer me, ServerPlayer human) {
		if (this.mode == Mode.COMPANION) {
			LivingEntity target = human.getLastHurtMob();
			if (human.tickCount - human.getLastHurtMobTimestamp() < ATTACK_MEMORY_TICKS && this.canAttack(me, target)) {
				return target;
			}
		}
		LivingEntity attacker = me.getLastHurtByMob();
		return me.tickCount - me.getLastHurtByMobTimestamp() < ATTACK_MEMORY_TICKS && this.canAttack(me, attacker) ? attacker : null;
	}

	private boolean canAttack(ServerPlayer me, @Nullable LivingEntity target) {
		return target != null && !(target instanceof Player) && target.isAlive() && target.level() == me.level()
				&& target.distanceToSqr(me) < 24 * 24;
	}

	private void fight(ServerPlayer me, LivingEntity target) {
		if (me.getAbilities().flying && me.distanceTo(target) > ATTACK_REACH) {
			this.flyTo(me, target.position().add(0, 0.5, 0));
			return;
		}
		if (me.distanceTo(target) > ATTACK_REACH || !me.hasLineOfSight(target)) {
			this.walkTo(me, target.position(), true);
			return;
		}
		this.stop(me);
		lookToward(me, target.getEyePosition());
		if (me.getAttackStrengthScale(0.5F) >= 1) {
			me.attack(target);
			me.swing(InteractionHand.MAIN_HAND, SwingAnimation.DEFAULT, true);
		}
	}

	// ---------------------------------------------------------------- volar en creativo

	private static boolean canFly(ServerPlayer me) {
		return me.getAbilities().mayfly && !me.isSpectator();
	}

	/** Vuela cuando el humano vuela; aterriza a su lado cuando este baja. Devuelve false si toca caminar. */
	private boolean fly(ServerPlayer me, ServerPlayer human) {
		if (!human.getAbilities().flying) {
			if (!me.getAbilities().flying) {
				return false;
			}
			if (me.position().distanceTo(human.position()) < 6) {
				this.land(me);
				return true;
			}
		}
		me.getAbilities().flying = true;
		Vec3 offset = me.position().subtract(human.position());
		double distance = offset.length();
		if (distance < 4) {
			this.stop(me);
			me.setDeltaMovement(me.getDeltaMovement().scale(0.5));
			lookToward(me, human.getEyePosition());
		} else {
			this.flyTo(me, human.position().add(offset.scale(3 / distance)));
		}
		this.forgetPath();
		this.resetProgress(me);
		return true;
	}

	private void flyTo(ServerPlayer me, Vec3 goal) {
		this.stop(me);
		Vec3 way = goal.subtract(me.position());
		double distance = way.length();
		if (distance < 0.1) {
			return;
		}
		Vec3 speed = way.scale(Math.min(1.1, 0.15 + distance * 0.08) / distance);
		if (me.horizontalCollision) {
			// Sube para pasar por encima.
			speed = new Vec3(speed.x, 0.5, speed.z);
		}
		me.setDeltaMovement(speed);
		lookToward(me, goal.add(0, me.getEyeHeight(), 0));
	}

	private void land(ServerPlayer me) {
		this.stop(me);
		if (me.onGround() || !canFly(me)) {
			me.getAbilities().flying = false;
			return;
		}
		me.setDeltaMovement(0, -0.4, 0);
	}

	/** El humano esta en el aire: aparece a su espalda, lejos, y se acerca volando. */
	private static boolean appearInTheAir(ServerPlayer me, ServerPlayer human) {
		ServerLevel level = human.level();
		RandomSource random = me.getRandom();
		for (int attempt = 0; attempt < 60; attempt++) {
			double angle = Math.toRadians(human.getYRot() + 180 + random.nextInt(91) - 45);
			double radius = 20 + random.nextInt(9);
			BlockPos feet = BlockPos.containing(human.getX() - Math.sin(angle) * radius, human.getY() + random.nextInt(7) - 2, human.getZ() + Math.cos(angle) * radius);
			if (isFree(level, feet) && isFree(level, feet.above())) {
				me.teleportTo(level, feet.getX() + 0.5, feet.getY(), feet.getZ() + 0.5, java.util.Set.of(), human.getYRot(), 0, true);
				me.getAbilities().flying = true;
				return true;
			}
		}
		return false;
	}

	// ---------------------------------------------------------------- quedarse por ahi

	private void hangOut(ServerPlayer me, ServerPlayer human) {
		if (me.getAbilities().flying) {
			this.land(me);
			return;
		}
		RandomSource random = me.getRandom();
		boolean leaving = false;
		if (this.leaveTicks > 0) {
			this.leaveTicks--;
			leaving = me.level() == human.level() && me.position().distanceTo(human.position()) < FAR_ENOUGH;
			this.anchor = me.position();
			if (!leaving) {
				this.leaveTicks = 0;
			}
		}
		if (this.path != null) {
			if (this.advance(me, false) && !this.isStuck(me)) {
				return;
			}
			this.forgetPath();
			this.stop(me);
			this.restTicks = leaving ? 0 : 60 + random.nextInt(160);
		}
		if (this.restTicks > 0) {
			this.restTicks--;
			this.stop(me);
			if (random.nextInt(50) == 0) {
				actions(me).look(me.getYRot() + random.nextInt(121) - 60, random.nextInt(21) - 10);
			}
			return;
		}
		if (this.repathTicks > 0) {
			return;
		}
		Vec3 goal;
		if (leaving) {
			Vec3 away = me.position().subtract(human.position());
			double angle = Math.atan2(away.z, away.x) + (random.nextDouble() - 0.5) * 1.5;
			goal = me.position().add(Math.cos(angle) * 14, 0, Math.sin(angle) * 14);
		} else {
			goal = this.anchor.add(random.nextInt(WANDER_RADIUS * 2 + 1) - WANDER_RADIUS, 0, random.nextInt(WANDER_RADIUS * 2 + 1) - WANDER_RADIUS);
		}
		this.findPath(me, surface(me.level(), goal));
		this.resetProgress(me);
	}

	// ---------------------------------------------------------------- caminar

	private void walkTo(ServerPlayer me, Vec3 goal, boolean sprint) {
		if (this.path == null || this.repathTicks == 0) {
			Vec3 offset = goal.subtract(me.position());
			double distance = offset.horizontalDistance();
			BlockPos next = BlockPos.containing(goal);
			if (distance > PATH_RANGE - 4) {
				// Los destinos lejanos se recorren por tramos: el coste por busqueda queda limitado.
				next = surface(me.level(), me.position().add(offset.scale((PATH_RANGE - 8) / distance)));
			}
			this.findPath(me, next);
		}
		if (!this.advance(me, sprint)) {
			this.path = null;
			this.stop(me);
		}
	}

	/**
	 * Reutiliza el buscador de rutas de Minecraft, que ya evita lava, fuego y caidas. Necesita una criatura,
	 * asi que se le presta una que nunca entra en el mundo.
	 */
	private void findPath(ServerPlayer me, BlockPos goal) {
		this.repathTicks = REPATH_TICKS;
		this.pathIndex = 0;
		Zombie walker = new Zombie(EntityTypes.ZOMBIE, me.level());
		walker.snapTo(me.getX(), me.getY(), me.getZ(), me.getYRot(), 0);
		walker.setOnGround(true);
		walker.getAttribute(Attributes.FOLLOW_RANGE).setBaseValue(PATH_RANGE);
		this.path = walker.getNavigation().createPath(goal, 1);
	}

	/** Avanza por la ruta. Devuelve false cuando no hay ruta o ya termino. */
	private boolean advance(ServerPlayer me, boolean sprint) {
		while (this.path != null && this.pathIndex < this.path.getNodeCount()) {
			if (this.steer(me, this.path.getNodePos(this.pathIndex), sprint)) {
				this.pathIndex++;
				continue;
			}
			return true;
		}
		return false;
	}

	/** Camina hacia una casilla. Devuelve true si ya esta en ella. */
	boolean steer(ServerPlayer me, BlockPos node, boolean sprint) {
		double dx = node.getX() + 0.5 - me.getX();
		double dz = node.getZ() + 0.5 - me.getZ();
		if (dx * dx + dz * dz < 0.36 && Math.abs(node.getY() - me.getY()) < 1.2) {
			return true;
		}
		EntityPlayerActionPack actions = actions(me);
		float wanted = (float) Math.toDegrees(Math.atan2(-dx, dz));
		float turn = Mth.wrapDegrees(wanted - me.getYRot());
		actions.look(me.getYRot() + Math.clamp(turn, -30, 30), 0);
		// Primero gira: asi no se sale del camino en las esquinas.
		actions.setForward(Math.abs(turn) < 60 ? 1 : 0);
		if (me.isSprinting() != sprint) {
			actions.setSprinting(sprint);
		}
		if (node.getY() > me.getY() + 0.6 && dx * dx + dz * dz < 2.5 || me.horizontalCollision) {
			jump(me);
		}
		return false;
	}

	void stop(ServerPlayer me) {
		actions(me).setForward(0);
		if (me.isSprinting()) {
			actions(me).setSprinting(false);
		}
	}

	private void forgetPath() {
		this.path = null;
		this.repathTicks = 0;
	}

	void resetProgress(ServerPlayer me) {
		this.progressPosition = me.position();
		this.stuckTicks = 0;
	}

	boolean isStuck(ServerPlayer me) {
		if (me.position().distanceToSqr(this.progressPosition) > 9) {
			this.resetProgress(me);
		}
		return ++this.stuckTicks > STUCK_TICKS;
	}

	private static void jump(ServerPlayer me) {
		actions(me).start(EntityPlayerActionPack.ActionType.JUMP, EntityPlayerActionPack.Action.once());
	}

	static void lookToward(ServerPlayer me, Vec3 point) {
		actions(me).lookAt(point);
	}

	private static BlockPos surface(ServerLevel level, Vec3 point) {
		int x = Mth.floor(point.x);
		int z = Mth.floor(point.z);
		return new BlockPos(x, level.getHeight(Heightmap.Types.MOTION_BLOCKING_NO_LEAVES, x, z), z);
	}

	private static EntityPlayerActionPack actions(ServerPlayer player) {
		return ((ServerPlayerInterface) player).getActionPack();
	}

	// ---------------------------------------------------------------- ultimo recurso

	/** Solo si no encontro ninguna forma de llegar: aparece cerca de el, en un sitio seguro. */
	private static void teleportNear(ServerPlayer me, ServerPlayer human) {
		ServerLevel level = human.level();
		RandomSource random = me.getRandom();
		for (int attempt = 0; attempt < 40; attempt++) {
			BlockPos feet = human.blockPosition().offset(random.nextInt(13) - 6, random.nextInt(5) - 2, random.nextInt(13) - 6);
			BlockPos floor = feet.below();
			if (level.getBlockState(floor).isFaceSturdy(level, floor, Direction.UP) && isFree(level, feet) && isFree(level, feet.above())) {
				me.teleportTo(level, feet.getX() + 0.5, feet.getY(), feet.getZ() + 0.5, java.util.Set.of(), me.getYRot(), 0, true);
				return;
			}
		}
	}

	private static boolean isFree(ServerLevel level, BlockPos pos) {
		return level.getBlockState(pos).getCollisionShape(level, pos).isEmpty() && level.getFluidState(pos).isEmpty();
	}
}
