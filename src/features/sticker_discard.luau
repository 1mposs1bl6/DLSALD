--- Discards the stickers selected in Configure Stickers (Discard)
const Types = require("@s/types")
const StateConfig = require("@s/core/config").State
const State = require("@s/state")
const Remotes = require("@s/remotes")

const DISCARD_DELAY = 1

--- Only normal stickers, the game asks several times before it discards cubs, hive skins or vouchers
const function is_unwanted(file: Types.StickerFile): boolean
	const sticker = Remotes.GetStickerType(file)
	return sticker ~= nil
		and sticker.CosmeticType == "Sticker"
		and StateConfig.discard_stickers[sticker.Name] == true
		and not file:IsPlaced()
end

const function DiscardUnwanted()
	if not next(StateConfig.discard_stickers) then
		return
	end

	const stickers = Remotes.Cache().Stickers
	for _, list in { stickers.Book, stickers.Inbox } do
		const files = (list :: any) :: { Types.StickerFile }

		for _, file in table.clone(files) do
			--the game makes the file usable when it's first needed
			if not file.IsPlaced or not is_unwanted(file) then
				continue
			end

			const sticker = assert(Remotes.GetStickerType(file))
			const console = assert(State.Console)
			console.Log(`Discarding {sticker.Name}`);

			(Remotes.Event :: any).StickerDiscard(file, false)
			task.wait(DISCARD_DELAY)
			if not StateConfig.stacker_discard then
				return
			end
		end
	end
end

return {
	DiscardUnwanted = DiscardUnwanted,
}
