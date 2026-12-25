package io.github.minecraftbrothers;

import java.util.List;
import net.minecraft.core.BlockPos;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.util.RandomSource;
import net.minecraft.world.InteractionHand;
import net.minecraft.world.item.component.SwingAnimation;
import net.minecraft.world.level.ClipContext;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.phys.HitResult;
import net.minecraft.world.phys.Vec3;
import org.jspecify.annotations.Nullable;

/**
 * Llegada del hermano al que llaman desde lejos. Aparece donde el humano no lo ve y recorre a pie el resto;
 * si no hay paso, excava mucho mas rapido que un jugador. No recibe dano hasta llegar.
 */
final class Arrival {
	private static final int WALK_ONLY_TRIES = 15;
	private static final int CAVE_TRIES = 60;
	private static final int MAX_TRIES = 200;
	private static final int DIG_TICKS = 2;
	private static final int REPLAN_TICKS = 30;

	enum Result { WORKING, ARRIVED, FAILED }

	private final BrotherBrain brain;
	private boolean searching;
	private int tries;
	private @Nullable List<BlockPos> path;
	private BlockPos previous = BlockPos.ZERO;
	private BlockPos plannedGoal = BlockPos.ZERO;
	private int index;
	private int replanTicks;
	private int failures;
	private int digTicks;
	private @Nullable BlockPos openedDoor;

	/** @param fromAfar true para aparecer cerca sin ser visto; false para venir desde donde esta */
	Arrival(BrotherBrain brain, boolean fromAfar) {
		this.brain = brain;
		this.searching = fromAfar;
	}

	Result tick(ServerPlayer me, ServerPlayer human) {
		this.closeDoorBehind(me);
		BlockPos goal = groundBelow(human);
		if (goal == null) {
			// Salta, vuela o nada: se espera a que pise suelo.
			this.brain.stop(me);
			return this.searching && ++this.tries > MAX_TRIES ? Result.FAILED : Result.WORKING;
		}
		if (this.searching) {
			this.brain.stop(me);
			this.search(me, human, goal);
			return this.tries > MAX_TRIES ? Result.FAILED : Result.WORKING;
		}
		if (me.level() != human.level() || me.distanceTo(human) > BrotherBrain.TOO_FAR + 8) {
			this.restart();
			return Result.WORKING;
		}
		if (me.distanceTo(human) < 4 && me.hasLineOfSight(human)) {
			this.brain.stop(me);
			return Result.ARRIVED;
		}
		return this.walk(me, goal);
	}

	private void restart() {
		this.searching = true;
		this.path = null;
		this.failures = 0;
		this.tries = 0;
	}

	// ---------------------------------------------------------------- aparecer sin ser visto

	private void search(ServerPlayer me, ServerPlayer human, BlockPos goal) {
		this.tries++;
		ServerLevel level = human.level();
		boolean dig = this.tries > WALK_ONLY_TRIES;
		boolean buried = this.tries > CAVE_TRIES;
		BlockPos spot = this.hiddenSpot(level, human, buried);
		if (spot == null) {
			return;
		}
		// Una sola busqueda de ruta por tick.
		List<BlockPos> route = TunnelPlanner.plan(level, spot, goal, dig, dig ? 4000 : 1500);
		if (route == null) {
			return;
		}
		if (buried) {
			level.destroyBlock(spot, false, me);
			level.destroyBlock(spot.above(), false, me);
		}
		me.teleportTo(level, spot.getX() + 0.5, spot.getY(), spot.getZ() + 0.5, java.util.Set.of(), me.getYRot(), 0, true);
		this.searching = false;
		this.follow(route, spot, goal);
		this.brain.resetProgress(me);
	}

	private @Nullable BlockPos hiddenSpot(ServerLevel level, ServerPlayer human, boolean buried) {
		RandomSource random = human.getRandom();
		for (int sample = 0; sample < 30; sample++) {
			double angle = random.nextDouble() * Math.PI * 2;
			double radius = 12 + random.nextDouble() * 12;
			BlockPos middle = BlockPos.containing(human.getX() + Math.cos(angle) * radius,
					human.getY() + random.nextInt(9) - 4, human.getZ() + Math.sin(angle) * radius);
			for (int step = 0; step < 9; step++) {
				BlockPos feet = middle.above(step % 2 == 0 ? step / 2 : -(step + 1) / 2);
				boolean valid = buried ? TunnelPlanner.isBuriedSpot(level, feet) : TunnelPlanner.isStandable(level, feet);
				if (valid && isHidden(level, human, feet)) {
					return feet;
				}
			}
		}
		return null;
	}

	/** Lo tapa el terreno, o queda a la espalda del humano y lejos. */
	private static boolean isHidden(ServerLevel level, ServerPlayer human, BlockPos feet) {
		Vec3 eye = human.getEyePosition();
		Vec3 base = Vec3.atBottomCenterOf(feet);
		Vec3 direction = base.subtract(eye).normalize();
		if (human.getLookAngle().dot(direction) < -0.2 && base.distanceTo(eye) > 14) {
			return true;
		}
		for (double height : new double[] {0.2, 1, 1.7}) {
			Vec3 point = base.add(0, height, 0);
			if (level.clip(new ClipContext(eye, point, ClipContext.Block.VISUAL, ClipContext.Fluid.NONE, human)).getType() == HitResult.Type.MISS) {
				return false;
			}
		}
		return true;
	}

	private static @Nullable BlockPos groundBelow(ServerPlayer human) {
		BlockPos feet = human.blockPosition();
		for (int depth = 0; depth < 4; depth++) {
			if (TunnelPlanner.isStandable(human.level(), feet.below(depth))) {
				return feet.below(depth);
			}
		}
		return null;
	}

	// ---------------------------------------------------------------- caminar y excavar

	private void follow(List<BlockPos> route, BlockPos start, BlockPos goal) {
		this.path = route;
		this.index = 0;
		this.previous = start;
		this.plannedGoal = goal;
		this.replanTicks = REPLAN_TICKS;
	}

	private Result walk(ServerPlayer me, BlockPos goal) {
		boolean finished = this.path == null || this.index >= this.path.size();
		if (this.replanTicks > 0) {
			this.replanTicks--;
		} else if (finished || goal.distManhattan(this.plannedGoal) > 2) {
			ServerLevel level = me.level();
			BlockPos start = me.blockPosition();
			List<BlockPos> route = TunnelPlanner.plan(level, start, goal, false, 1500);
			if (route == null) {
				route = TunnelPlanner.plan(level, start, goal, true, 4000);
			}
			if (route != null) {
				this.follow(route, start, goal);
				this.failures = 0;
				finished = route.isEmpty();
			} else {
				this.replanTicks = REPLAN_TICKS;
				if (++this.failures > 3) {
					this.restart();
					return Result.WORKING;
				}
			}
		}
		if (this.brain.isStuck(me)) {
			this.restart();
			return Result.WORKING;
		}
		if (finished || this.path == null) {
			this.brain.stop(me);
			return Result.WORKING;
		}

		BlockPos next = this.path.get(this.index);
		boolean clear = this.clear(me, this.previous, next);
		if (clear && this.index + 1 < this.path.size()) {
			// Va abriendo un paso por delante para no frenarse.
			this.clear(me, next, this.path.get(this.index + 1));
		}
		if (!clear) {
			this.brain.stop(me);
			return Result.WORKING;
		}
		if (this.brain.steer(me, next, true)) {
			this.previous = next;
			this.index++;
		}
		return Result.WORKING;
	}

	/** Rompe como mucho un bloque. Devuelve true cuando ya se puede pasar. */
	private boolean clear(ServerPlayer me, BlockPos from, BlockPos to) {
		ServerLevel level = me.level();
		if (this.digTicks > 0) {
			this.digTicks--;
		}
		for (BlockPos pos : TunnelPlanner.cellsToClear(from, to)) {
			BlockState state = level.getBlockState(pos);
			if (TunnelPlanner.isOpen(level, pos)) {
				continue;
			}
			if (TunnelPlanner.isWoodenDoor(state)) {
				DoorBlock door = (DoorBlock) state.getBlock();
				if (!door.isOpen(state)) {
					door.setOpen(me, level, state, pos, true);
					this.openedDoor = pos;
				}
				continue;
			}
			if (!TunnelPlanner.canDig(level, pos)) {
				// El terreno cambio: hay que buscar otra ruta.
				this.path = null;
				this.replanTicks = 0;
				return false;
			}
			if (this.digTicks == 0) {
				this.digTicks = DIG_TICKS;
				BrotherBrain.lookToward(me, Vec3.atCenterOf(pos));
				me.swing(InteractionHand.MAIN_HAND, SwingAnimation.DEFAULT, true);
				level.destroyBlock(pos, false, me);
				this.brain.resetProgress(me);
			}
			return false;
		}
		return true;
	}

	private void closeDoorBehind(ServerPlayer me) {
		if (this.openedDoor == null || me.position().distanceToSqr(Vec3.atBottomCenterOf(this.openedDoor)) < 4) {
			return;
		}
		BlockState state = me.level().getBlockState(this.openedDoor);
		if (TunnelPlanner.isWoodenDoor(state)) {
			((DoorBlock) state.getBlock()).setOpen(me, me.level(), state, this.openedDoor, false);
		}
		this.openedDoor = null;
	}
}
