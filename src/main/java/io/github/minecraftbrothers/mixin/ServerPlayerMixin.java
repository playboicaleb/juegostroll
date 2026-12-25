package io.github.minecraftbrothers.mixin;

import io.github.minecraftbrothers.MinecraftBrothers;
import net.minecraft.network.chat.Component;
import net.minecraft.server.level.ServerPlayer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** El nombre del hermano tambien en la lista de jugadores. */
@Mixin(ServerPlayer.class)
abstract class ServerPlayerMixin {
	@Inject(method = "getTabListDisplayName", at = @At("HEAD"), cancellable = true)
	private void minecraftBrothers$listName(CallbackInfoReturnable<Component> cir) {
		String name = MinecraftBrothers.displayName((ServerPlayer) (Object) this);
		if (name != null) {
			cir.setReturnValue(Component.literal(name));
		}
	}
}
