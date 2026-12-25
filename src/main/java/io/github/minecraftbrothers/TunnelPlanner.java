package io.github.minecraftbrothers;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.PriorityQueue;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.tags.BlockTags;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.FallingBlock;
import net.minecraft.world.level.block.state.BlockState;
import org.jspecify.annotations.Nullable;

/**
 * Busca un camino hasta el humano, abriendo puertas de madera y, si hace falta, un tunel. Solo rompe roca
 * y tierra naturales: nunca cofres, menas ni construcciones de otros materiales, y nunca junto a agua o lava.
 */
final class TunnelPlanner {
	private static final double DIG_COST = 1.5;

	private TunnelPlanner() {
	}

	private record Node(BlockPos pos, double cost, double estimate) {
	}

	/** Casillas donde poner los pies, sin incluir la inicial; null si no hay camino dentro del presupuesto. */
	static @Nullable List<BlockPos> plan(ServerLevel level, BlockPos start, BlockPos goal, boolean dig, int budget) {
		PriorityQueue<Node> open = new PriorityQueue<>((a, b) -> Double.compare(a.estimate, b.estimate));
		Map<BlockPos, Double> best = new HashMap<>();
		Map<BlockPos, BlockPos> cameFrom = new HashMap<>();
		open.add(new Node(start, 0, start.distManhattan(goal)));
		best.put(start, 0.0);
		while (!open.isEmpty() && budget-- > 0) {
			Node node = open.poll();
			if (node.cost > best.get(node.pos)) {
				continue;
			}
			if (node.pos.distManhattan(goal) <= 1) {
				List<BlockPos> path = new ArrayList<>();
				for (BlockPos pos = node.pos; !pos.equals(start); pos = cameFrom.get(pos)) {
					path.add(pos);
				}
				Collections.reverse(path);
				return path;
			}
			for (Direction direction : Direction.Plane.HORIZONTAL) {
				for (int rise = 1; rise >= -3; rise--) {
					BlockPos next = node.pos.relative(direction).above(rise);
					double step = stepCost(level, node.pos, next, dig);
					if (Double.isInfinite(step)) {
						continue;
					}
					double cost = node.cost + step;
					if (cost < best.getOrDefault(next, Double.MAX_VALUE)) {
						best.put(next, cost);
						cameFrom.put(next, node.pos);
						open.add(new Node(next, cost, cost + next.distManhattan(goal)));
					}
				}
			}
		}
		return null;
	}

	private static double stepCost(ServerLevel level, BlockPos from, BlockPos to, boolean dig) {
		if (!hasFloor(level, to)) {
			return Double.POSITIVE_INFINITY;
		}
		double cost = 1 + Math.abs(to.getY() - from.getY()) * 0.5;
		for (BlockPos pos : cellsToClear(from, to)) {
			if (isOpen(level, pos)) {
				continue;
			}
			if (isWoodenDoor(level.getBlockState(pos))) {
				cost += 0.5;
			} else if (dig && canDig(level, pos)) {
				cost += DIG_COST;
			} else {
				return Double.POSITIVE_INFINITY;
			}
		}
		return cost;
	}

	/** Huecos que deben estar libres para pasar de una casilla a otra. */
	static List<BlockPos> cellsToClear(BlockPos from, BlockPos to) {
		List<BlockPos> cells = new ArrayList<>();
		if (to.getY() > from.getY()) {
			cells.add(from.above(2));
		}
		for (int y = Math.max(from.getY(), to.getY()) + 1; y >= to.getY(); y--) {
			cells.add(new BlockPos(to.getX(), y, to.getZ()));
		}
		return cells;
	}

	static boolean isStandable(ServerLevel level, BlockPos feet) {
		return hasFloor(level, feet) && isOpen(level, feet) && isOpen(level, feet.above());
	}

	/** Roca maciza donde se puede abrir un hueco de dos bloques. */
	static boolean isBuriedSpot(ServerLevel level, BlockPos feet) {
		return hasFloor(level, feet) && canDig(level, feet) && canDig(level, feet.above());
	}

	private static boolean hasFloor(ServerLevel level, BlockPos feet) {
		BlockPos floor = feet.below();
		BlockState state = level.getBlockState(floor);
		return state.isFaceSturdy(level, floor, Direction.UP) && !state.is(Blocks.MAGMA_BLOCK) && !state.is(BlockTags.CAMPFIRES);
	}

	static boolean isOpen(ServerLevel level, BlockPos pos) {
		BlockState state = level.getBlockState(pos);
		return state.getCollisionShape(level, pos).isEmpty() && state.getFluidState().isEmpty() && !state.is(BlockTags.FIRE)
				&& !state.is(Blocks.COBWEB) && !state.is(Blocks.POWDER_SNOW) && !state.is(Blocks.SWEET_BERRY_BUSH) && !state.is(Blocks.WITHER_ROSE);
	}

	static boolean isWoodenDoor(BlockState state) {
		return state.is(BlockTags.WOODEN_DOORS) && state.getBlock() instanceof DoorBlock;
	}

	static boolean canDig(ServerLevel level, BlockPos pos) {
		BlockState state = level.getBlockState(pos);
		boolean natural = state.is(BlockTags.BASE_STONE_OVERWORLD) || state.is(BlockTags.BASE_STONE_NETHER) || state.is(BlockTags.DIRT)
				|| state.is(Blocks.GRASS_BLOCK) || state.is(Blocks.GRAVEL) || state.is(Blocks.CLAY) || state.is(Blocks.SANDSTONE) || state.is(Blocks.END_STONE);
		if (!natural || level.getBlockState(pos.above()).getBlock() instanceof FallingBlock) {
			return false;
		}
		for (Direction direction : Direction.values()) {
			if (!level.getFluidState(pos.relative(direction)).isEmpty()) {
				return false;
			}
		}
		return true;
	}
}
