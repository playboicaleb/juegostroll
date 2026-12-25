package io.github.minecraftbrothers;

/** Los dos unicos protagonistas. */
public enum Brother {
	/** Cuerpo de la cuenta con la que se abre Minecraft. */
	ONE,
	/** Cuerpo creado con el sistema de jugadores artificiales de Carpet. */
	TWO;

	public Brother other() {
		return this == ONE ? TWO : ONE;
	}
}
