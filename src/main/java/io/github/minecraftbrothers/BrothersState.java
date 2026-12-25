package io.github.minecraftbrothers;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.UUID;

/**
 * Estado propio de cada mundo. Inventario, salud, posicion y experiencia NO se copian aqui: su unica
 * fuente es el archivo de jugador de Minecraft, para que no puedan existir dos copias distintas.
 */
final class BrothersState {
	private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();

	/** Identidad del segundo hermano. No depende del nombre: cambiarlo no pierde el inventario. */
	UUID secondBrotherId = UUID.randomUUID();
	Brother active = Brother.ONE;

	static BrothersState load(Path file) throws IOException {
		if (!Files.exists(file)) {
			return new BrothersState();
		}
		try {
			BrothersState state = GSON.fromJson(Files.readString(file), BrothersState.class);
			if (state == null || state.secondBrotherId == null || state.active == null) {
				throw new IOException("Estado incompleto en " + file);
			}
			return state;
		} catch (JsonParseException e) {
			// Generar otra identidad ocultaria el inventario del segundo hermano: mejor avisar.
			throw new IOException("Estado ilegible en " + file, e);
		}
	}

	void save(Path file) throws IOException {
		Path temporary = file.resolveSibling(file.getFileName() + ".tmp");
		Files.writeString(temporary, GSON.toJson(this));
		try {
			Files.move(temporary, file, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
		} catch (AtomicMoveNotSupportedException e) {
			Files.move(temporary, file, StandardCopyOption.REPLACE_EXISTING);
		}
	}
}
