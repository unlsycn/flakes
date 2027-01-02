import type { ExtensionAPI, ExtensionContext, MessageEndEvent } from "@oh-my-pi/pi-coding-agent";

export default function collapseTurn(pi: ExtensionAPI) {
	// Only the first successful call draws a row. Ctrl+O bypasses presenters.
	const folded = new Map<string, number>();
	let pending: string[] = [];

	function collect(message: MessageEndEvent["message"], ids: string[]) {
		if (message.role === "toolResult" && !message.isError && message.toolName !== "ask") {
			ids.push(message.toolCallId);
		}
	}

	function fold(ids: string[]) {
		for (const id of ids) folded.set(id, id === ids[0] ? ids.length : 0);
	}

	function restore(_event: unknown, ctx: ExtensionContext) {
		if (ctx.mode !== "tui" || ctx.agent.kind === "sub") return;
		folded.clear();
		pending.length = 0;
		const ids: string[] = [];
		for (const entry of ctx.sessionManager.getBranch()) {
			if (entry.type !== "message") continue;
			const { message } = entry;
			collect(message, ids);
			// A tool-use step is not a turn boundary. Leave unfinished tails open.
			if (message.role !== "assistant" || message.stopReason === "toolUse") continue;
			if (message.content.some(part => part.type === "toolCall")) continue;
			fold(ids);
			ids.length = 0;
		}
		if (folded.size) ctx.ui.refreshTranscript([...folded.keys()]);
	}

	pi.on("session_start", restore);
	pi.on("session_switch", restore);
	pi.on("session_branch", restore);
	pi.on("session_tree", restore);
	pi.on("message_end", ({ message }, ctx) => {
		if (ctx.mode === "tui" && ctx.agent.kind === "main") collect(message, pending);
	});
	pi.on("agent_end", ({ willContinue }, ctx) => {
		if (willContinue || !pending.length) return;
		fold(pending);
		ctx.ui.refreshTranscript(pending);
		pending = [];
	});

	pi.registerTranscriptPresenter(block => {
		if (block.type !== "toolCall" || block.isError || block.isPartial) return;
		const count = folded.get(block.id);
		if (count === undefined) return;
		if (count === 0) return "hidden";
		return { compact: { label: `${count} tool call${count === 1 ? "" : "s"} · Ctrl+O to expand` } };
	});
}
