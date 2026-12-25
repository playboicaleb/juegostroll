package io.github.minecraftbrothers;

import carpet.fakes.ServerPlayerInterface;
import carpet.helpers.EntityPlayerActionPack;
import carpet.patches.EntityPlayerMPFake;
import carpettisaddition.commands.possession.PossessionCheckResult;
import carpettisaddition.commands.possession.PossessionManager;
import carpettisaddition.commands.possession.PossessionSession;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Path;
import java.util.LinkedHashSet;
import java.util.Set;
import net.minecraft.core.registries.Registries;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.resources.Identifier;
import net.minecraft.resources.ResourceKey;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.server.network.ServerGamePacketListenerImpl;
import net.minecraft.server.players.NameAndId;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.GameType;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.portal.TeleportTransition;
import net.minecraft.world.level.storage.LevelResource;
import net.minecraft.world.phys.Vec3;
import org.jspecify.annotations.Nullable;

/**
 * Mantiene dos cuerpos y un solo humano.
 *
 * <p>El hermano ONE es el jugador de la cuenta; el TWO, un jugador artificial de Carpet. La posesion de
 * Carpet TIS Addition mueve la conexion del humano entre ambos sin destruir ninguno. Mientras el humano
 * controla a TWO, TIS simula a ONE en el servidor y su Action Pack sigue activo, asi que la IA puede
 * mover a cualquiera de los dos con la misma interfaz y no hace falta un tercer personaje.
 *
 * <p>Aqui solo se guarda quien DEBE estar controlado; quien lo ESTA se pregunta siempre a TIS. Cada tick
 * se corrige la diferencia, de modo que una separacion forzada se recupera sola.
 *
 * <p>Todo se ejecuta en el hilo del servidor.
 */
public final class BrothersManager {
	private static final int RETRY_TICKS = 20;
	private static final int SPAWN_RETRY_TICKS = 20 * 30;

	private final MinecraftServer server;
	private final Path stateFile;
	private final BrothersState state;
	private final String firstBrotherName;
	private final String secondBrotherName;
	private final BrotherBrain brain = new BrotherBrain();
	private final Set<ServerPlayer> rescues = new LinkedHashSet<>();

	private volatile Brother publishedControlled = Brother.ONE;
	private @Nullable Brother lastControlled;
	private @Nullable Float healthToRestore;
	private @Nullable GameType sharedGameMode;
	private int spawnCooldown;
	private int switchCooldown = RETRY_TICKS;

	BrothersManager(MinecraftServer server) {
		this.server = server;
		this.stateFile = server.getWorldPath(LevelResource.ROOT).resolve(MinecraftBrothers.MOD_ID + ".json");
		BrothersConfig config = BrothersConfig.load();
		this.firstBrotherName = config.firstBrotherName;
		this.secondBrotherName = config.secondBrotherName;
		boolean newWorld = !java.nio.file.Files.exists(this.stateFile);
		try {
			this.state = BrothersState.load(this.stateFile);
			this.state.save(this.stateFile);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		Difficulty difficulty = server.getWorldData().getDifficulty();
		if (newWorld && (difficulty == Difficulty.NORMAL || difficulty == Difficulty.HARD)) {
			server.setDifficulty(Difficulty.EASY, true);
		}
	}

	/** Solo para pruebas: deja quieto al hermano libre. */
	public static volatile boolean brainPaused;

	// ---------------------------------------------------------------- consultas

	/**
	 * El inventario y el hambre del hermano que nadie controla no cambian. Se pregunta a TIS en el momento,
	 * para que valga tambien en el tick exacto del cambio. Solo en el hilo del servidor.
	 */
	public boolean isAutonomous(Object entity) {
		return entity instanceof ServerPlayer player && this.server.isSameThread() && player == this.body(this.controlled().other());
	}

	/** Que hermano es un jugador del servidor, o null si es otra persona. */
	public @Nullable Brother brotherOf(ServerPlayer player) {
		if (player instanceof EntityPlayerMPFake) {
			return player.getUUID().equals(this.state.secondBrotherId) ? Brother.TWO : null;
		}
		return this.server.isSingleplayerOwner(player.nameAndId()) ? Brother.ONE : null;
	}

	public String nameOf(Brother brother) {
		return brother == Brother.ONE ? this.firstBrotherName : this.secondBrotherName;
	}

	public boolean isCompanion() {
		return this.brain.mode() == BrotherBrain.Mode.COMPANION;
	}

	/** El hermano que viene de camino es inmortal hasta llegar. */
	public boolean isArriving(Object entity) {
		return this.brain.isArriving() && this.isAutonomous(entity);
	}

	public MinecraftServer server() {
		return this.server;
	}

	/** Boton verde del telefono. */
	public boolean toggleCall() {
		ServerPlayer free = this.autonomousBody();
		ServerPlayer human = this.body(this.state.active);
		if (free == null || human == null) {
			return false;
		}
		this.brain.toggleCall(free, human);
		return true;
	}

	/** Cuerpo de un hermano, o null si todavia no esta en el mundo. */
	public @Nullable ServerPlayer body(Brother brother) {
		if (brother == Brother.TWO) {
			return this.server.getPlayerList().getPlayer(this.state.secondBrotherId) instanceof EntityPlayerMPFake fake ? fake : null;
		}
		for (ServerPlayer player : this.server.getPlayerList().getPlayers()) {
			if (!(player instanceof EntityPlayerMPFake) && this.server.isSingleplayerOwner(player.nameAndId())) {
				return player;
			}
		}
		return null;
	}

	/** Quien esta realmente bajo control humano en este momento. */
	public Brother controlled() {
		ServerPlayer one = this.body(Brother.ONE);
		return one != null && PossessionManager.getInstance().findSessionByPlayer(one) != null ? Brother.TWO : Brother.ONE;
	}

	/** Copia de {@link #controlled()} que el hilo del cliente puede leer. */
	public Brother publishedControlled() {
		return this.publishedControlled;
	}

	/** Ambos cuerpos existen, el humano controla al elegido y el cliente termino de cambiar. */
	public boolean isSettled() {
		ServerPlayer one = this.body(Brother.ONE);
		return one != null && this.body(Brother.TWO) != null && this.healthToRestore == null
				&& this.controlled() == this.state.active && !this.isClientSwitching(one);
	}

	/**
	 * Unico punto por el que la IA obtiene un cuerpo. Devuelve null durante un cambio, asi que nunca puede
	 * haber dos controladores sobre el mismo personaje.
	 */
	public @Nullable ServerPlayer autonomousBody() {
		return this.isSettled() ? this.body(this.state.active.other()) : null;
	}

	public String describe() {
		StringBuilder text = new StringBuilder("Controlado: ").append(this.controlled()).append(", elegido: ").append(this.state.active);
		for (Brother brother : Brother.values()) {
			ServerPlayer body = this.body(brother);
			text.append("\n").append(brother).append(": ");
			if (body == null) {
				text.append("ausente");
			} else {
				text.append(this.nameOf(brother)).append(" en ").append(body.blockPosition().toShortString())
						.append(", salud ").append(body.getHealth());
			}
		}
		return text.toString();
	}

	// ---------------------------------------------------------------- cambio

	/** Pide cambiar de hermano. Devuelve false si todavia no es posible. */
	public boolean requestSwitch() {
		if (!this.isSettled()) {
			return false;
		}
		this.state.active = this.state.active.other();
		this.saveState();
		this.brain.onSwitch();
		this.switchCooldown = 0;
		return true;
	}

	void tick() {
		this.finishRescues();
		ServerPlayer one = this.body(Brother.ONE);
		if (one == null || one.hasDisconnected()) {
			return;
		}
		if (!this.ensureSecondBrother(one)) {
			return;
		}
		this.stopPreviousController();
		this.reconcile(one);
		this.shareGameMode(one);

		ServerPlayer free = this.autonomousBody();
		ServerPlayer human = this.body(this.state.active);
		if (free != null && human != null && !brainPaused) {
			this.brain.tick(free, human);
		}
	}

	private void reconcile(ServerPlayer one) {
		if (this.switchCooldown > 0) {
			this.switchCooldown--;
			return;
		}
		ServerPlayer two = this.body(Brother.TWO);
		if (two == null || this.controlled() == this.state.active || this.isClientSwitching(one)) {
			return;
		}
		this.switchCooldown = RETRY_TICKS;

		// Nadie hereda ordenes de movimiento del controlador anterior.
		halt(one);
		halt(two);

		PossessionManager possession = PossessionManager.getInstance();
		if (this.state.active == Brother.ONE) {
			possession.scheduleDetachForPlayer(one);
			return;
		}
		if (possession.isPlayerReservedForAttachment(one) || possession.isPlayerReservedForAttachment(two)) {
			return;
		}
		if (possession.isDrivingVehicle(one)) {
			one.stopRiding();
		}
		PossessionCheckResult check = possession.checkAttachmentState(one, two);
		if (check != PossessionCheckResult.OK) {
			MinecraftBrothers.LOGGER.warn("Cambio aplazado: {}", check);
			return;
		}
		possession.scheduleAttachment(one, two, result -> {
			if (result != PossessionManager.AttachmentRequestResult.ATTACHED) {
				MinecraftBrothers.LOGGER.warn("Cambio cancelado; se reintentara");
			}
		});
	}

	/** Los dos juegan siempre en el mismo modo: si cambia el de uno, cambia el del otro. */
	private void shareGameMode(ServerPlayer one) {
		ServerPlayer two = this.body(Brother.TWO);
		if (two == null || !this.isSettled()) {
			return;
		}
		GameType modeOne = one.gameMode.getGameModeForPlayer();
		GameType modeTwo = two.gameMode.getGameModeForPlayer();
		if (this.sharedGameMode == null) {
			this.sharedGameMode = this.state.active == Brother.ONE ? modeOne : modeTwo;
		} else if (modeOne != this.sharedGameMode) {
			this.sharedGameMode = modeOne;
		} else if (modeTwo != this.sharedGameMode) {
			this.sharedGameMode = modeTwo;
		}
		if (modeOne != this.sharedGameMode) {
			one.setGameMode(this.sharedGameMode);
		}
		if (modeTwo != this.sharedGameMode) {
			two.setGameMode(this.sharedGameMode);
		}
	}

	/** Cuando el control cambia, borra las ordenes que la IA hubiera dejado en el cuerpo del humano. */
	private void stopPreviousController() {
		Brother now = this.controlled();
		this.publishedControlled = now;
		if (now == this.lastControlled) {
			return;
		}
		this.lastControlled = now;
		ServerPlayer body = this.body(now);
		if (body != null) {
			halt(body);
		}
	}

	private boolean isClientSwitching(ServerPlayer one) {
		PossessionManager possession = PossessionManager.getInstance();
		PossessionSession session = possession.findSessionByPlayer(one);
		// Durante la posesion la conexion real no es la del cuerpo original.
		ServerGamePacketListenerImpl listener = session == null ? one.connection : session.getGameListener();
		return possession.isClientSwitchPending(listener);
	}

	/**
	 * Detiene de verdad un cuerpo. Con el cuerpo de la cuenta, el Action Pack deja puesta la ultima
	 * direccion al parar, y la inercia tambien pasaria al humano. La velocidad vertical se respeta para
	 * no anular una caida.
	 */
	private static void halt(ServerPlayer player) {
		actions(player).stopAll();
		player.xxa = 0;
		player.zza = 0;
		player.setJumping(false);
		player.setDeltaMovement(0, player.getDeltaMovement().y, 0);
	}

	private static EntityPlayerActionPack actions(ServerPlayer player) {
		return ((ServerPlayerInterface) player).getActionPack();
	}

	// ---------------------------------------------------------------- segundo hermano

	/** Crea o recupera al segundo hermano donde se guardo. Devuelve true cuando esta listo. */
	private boolean ensureSecondBrother(ServerPlayer one) {
		ServerPlayer two = this.body(Brother.TWO);
		if (two != null) {
			if (this.healthToRestore != null) {
				// Carpet siempre crea a sus jugadores con la salud completa.
				two.setHealth(this.healthToRestore);
				this.healthToRestore = null;
			}
			return true;
		}
		if (this.spawnCooldown > 0) {
			this.spawnCooldown--;
			return false;
		}
		if (this.controlled() == Brother.TWO || EntityPlayerMPFake.isSpawningPlayer(this.secondBrotherName)) {
			return false;
		}
		if (this.secondBrotherName.equalsIgnoreCase(one.getGameProfile().name())) {
			MinecraftBrothers.LOGGER.error("Los dos hermanos se llaman {}: cambia secondBrotherName", this.secondBrotherName);
			this.spawnCooldown = SPAWN_RETRY_TICKS;
			return false;
		}
		this.spawnCooldown = SPAWN_RETRY_TICKS;

		// Sin esto Carpet buscaria el nombre en Internet y podria usar un UUID distinto con y sin conexion,
		// es decir, otro inventario.
		NameAndId identity = new NameAndId(this.state.secondBrotherId, this.secondBrotherName);
		this.server.services().nameToIdCache().add(identity);

		Vec3 position = one.position();
		float yaw = one.getYRot();
		float pitch = 0;
		ResourceKey<Level> dimension = one.level().dimension();
		GameType gameMode = one.gameMode.getGameModeForPlayer();
		float health = one.getMaxHealth();

		CompoundTag saved = this.server.getPlayerList().loadPlayerData(identity).orElse(null);
		if (saved != null) {
			ListTag savedPosition = saved.getListOrEmpty("Pos");
			if (savedPosition.size() == 3) {
				position = new Vec3(savedPosition.getDoubleOr(0, position.x), savedPosition.getDoubleOr(1, position.y),
						savedPosition.getDoubleOr(2, position.z));
				ResourceKey<Level> savedDimension = savedDimension(saved.getStringOr("Dimension", ""));
				if (savedDimension != null) {
					dimension = savedDimension;
				}
			}
			ListTag rotation = saved.getListOrEmpty("Rotation");
			if (rotation.size() == 2) {
				yaw = rotation.getFloatOr(0, yaw);
				pitch = rotation.getFloatOr(1, pitch);
			}
			gameMode = GameType.byId(saved.getIntOr("playerGameType", gameMode.getId()));
			float savedHealth = saved.getFloatOr("Health", health);
			health = savedHealth > 0 ? savedHealth : health;
		}
		this.healthToRestore = health;
		if (!EntityPlayerMPFake.createFake(this.secondBrotherName, this.server, position, yaw, pitch, dimension, gameMode, false)) {
			MinecraftBrothers.LOGGER.error("Carpet no pudo crear al segundo hermano; se reintentara");
		}
		return false;
	}

	private @Nullable ResourceKey<Level> savedDimension(String id) {
		if (id.isEmpty()) {
			return null;
		}
		ResourceKey<Level> key = ResourceKey.create(Registries.DIMENSION, Identifier.parse(id));
		return this.server.getLevel(key) == null ? null : key;
	}

	// ---------------------------------------------------------------- muerte

	/**
	 * Un hermano que iba a morir vuelve a su cama o al punto de aparicion con todo su inventario. Evita la
	 * pantalla de muerte, que exige leer, y que Carpet elimine al jugador artificial.
	 */
	boolean rescueInsteadOfDying(ServerPlayer player) {
		if (player != this.body(Brother.ONE) && player != this.body(Brother.TWO)) {
			return false;
		}
		player.setHealth(player.getMaxHealth());
		// El traslado espera al final del tick: ahora mismo se esta procesando el golpe.
		this.rescues.add(player);
		return true;
	}

	private void finishRescues() {
		if (this.rescues.isEmpty()) {
			return;
		}
		Set<ServerPlayer> pending = new LinkedHashSet<>(this.rescues);
		this.rescues.clear();
		for (ServerPlayer player : pending) {
			if (player.isRemoved()) {
				continue;
			}
			player.stopRiding();
			player.removeAllEffects();
			player.clearFire();
			player.setAirSupply(player.getMaxAirSupply());
			player.getFoodData().setFoodLevel(20);
			player.setHealth(player.getMaxHealth());
			player.setDeltaMovement(Vec3.ZERO);
			player.resetFallDistance();
			actions(player).stopAll();
			TeleportTransition respawn = player.findRespawnPositionAndUseSpawnBlock(true, TeleportTransition.DO_NOTHING);
			Vec3 target = respawn.position();
			player.teleportTo(respawn.newLevel(), target.x, target.y, target.z, Set.of(), respawn.yRot(), 0, true);
		}
	}

	private void saveState() {
		try {
			this.state.save(this.stateFile);
		} catch (IOException e) {
			MinecraftBrothers.LOGGER.error("No se pudo guardar {}", this.stateFile, e);
		}
	}
}
