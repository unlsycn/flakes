import type { ExtensionAPI, ExtensionComposerVimState, ExtensionContext } from "@oh-my-pi/pi-coding-agent";
import { execFile } from "node:child_process";

function fcitx(...args: string[]) {
	const { promise, resolve } = Promise.withResolvers<string | undefined>();
	execFile("fcitx5-remote", ["--check", ...args], { timeout: 500 }, (error, stdout) => {
		resolve(error ? undefined : stdout.trim());
	});
	return promise;
}

export default function vimFcitx5(pi: ExtensionAPI) {
	const { DISPLAY, WAYLAND_DISPLAY, SSH_CONNECTION, SSH_TTY } = process.env;
	if ((!DISPLAY && !WAYLAND_DISPLAY) || SSH_CONNECTION || SSH_TTY) return;

	let unsubscribe: (() => void) | undefined;
	let previous: string | undefined;
	let commandMode = false;
	let pending = Promise.resolve();

	function switchMode(command: boolean) {
		if (command === commandMode) return;
		commandMode = command;
		// Serialize writes and skip stale requests when Esc and i arrive together.
		pending = pending.then(async () => {
			if (command !== commandMode) return;
			if (command && !previous) {
				const current = await fcitx("-n");
				if (!commandMode || !current || current === "keyboard-us") return;
				if ((await fcitx("-s", "keyboard-us")) !== undefined) previous = current;
			} else if (!command && previous) {
				await fcitx("-s", previous);
				previous = undefined;
			}
		});
	}

	function onVimChange({ mode }: ExtensionComposerVimState) {
		switchMode(mode === "normal" || mode === "visual" || mode === "visual-line");
	}

	function attach(_event: unknown, ctx: ExtensionContext) {
		if (ctx.mode !== "tui" || ctx.agent.kind !== "main") return;
		const { composer } = ctx.ui;
		if (!composer) return;
		unsubscribe?.();
		unsubscribe = composer.onVimChange(onVimChange);
		onVimChange(composer.vimState());
	}

	pi.on("session_start", attach);
	pi.on("session_switch", attach);
	pi.on("session_shutdown", () => {
		unsubscribe?.();
		switchMode(false);
		return pending;
	});
}
