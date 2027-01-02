--- Buying beequips from Dapper Bear and deleting the ones nobody wants
const Types = require("@s/types")
const Values = require("@s/core/config").Values

const State = require("@s/state")
const Player = require("@s/services").LocalPlayer
const Remotes = require("@s/remotes")
const Beequips = require("@s/utils/constants/beequips")

const OFFERS = 6
const STARS = 5
const DELETE_DELAY = 1

export type Offer = {
	read Name: string,
	read Index: number,
	read Potential: number,
}

--- The type is only the same as the offer's name for beequips
const function get_pack(offer: Types.CyclingShop): Types.CyclingShopPack?
	const pack = offer.Packs[1]
	return if pack and pack.Category == "Beequip" then pack else nil
end

const function can_afford(offer: Types.CyclingShop, data: Types.ClientStatCache): boolean
	for _, cost in offer.Cost do
		const have = if cost.Category == "Honey"
			then Player.CoreStats.Honey.Value
			elseif cost.Category == "Eggs" then data.Eggs[cost.Type :: Types.EggTypeName] or 0
			else 0

		if have < cost.Amount then
			return false
		end
	end
	return true
end

--- Offers from the selected slots which are wanted, unlocked and can be paid
const function GetOffers(data: Types.ClientStatCache, slots: number): { Offer }
	const offers: { Offer } = {}

	for i = 1, math.min(slots, OFFERS) do
		const offer = Remotes.CyclingShop[`Dapper Bundle {i}` :: Types.CyclingShopName]
		const pack = if offer then get_pack(offer) else nil
		if not offer or not pack or offer.CycleCount >= offer.CycleLimit then
			continue
		end

		const id = "bqs_buy_" .. Beequips.Key(pack.Type)
		const min = Values[id .. "_min"]
		const potential = (pack.Quality or 0) * STARS

		if
			Values[id] == true
			and potential >= (if type(min) == "number" then min else 0)
			and can_afford(offer, data)
			and (not offer.Requirements or Remotes.StatTools.CheckReqs(data, offer.Requirements :: any))
		then
			table.insert(offers, { Name = pack.Type, Index = i, Potential = potential })
		end
	end
	return offers
end

const function Buy(offer: Offer): boolean
	return (Remotes.Event :: any).ItemPackageEvent("Purchase", {
		Category = "Bundle",
		Type = `Dapper Bundle {offer.Index}`,
	}) and true or false
end

--- Never one with waxes on it, or one that can't be deleted for good anyway
const function is_unwanted(file: Types.BeequipFile): boolean
	const name = file.T
	const quality = file.Q
	const data = if name then Remotes.BeequipTypes[name :: Types.BeequipTypeName] else nil

	if not name or not quality or not data or (data :: any).Permanent then
		return false
	end

	const id = "bqs_del_" .. Beequips.Key(name)
	const max = Values[id .. "_max"]
	return Values[id] == true
		and type(max) == "number"
		and quality * STARS < max
		and (not file.W or #file.W == 0)
end

--- Only from the storage and the inbox, the case can have equipped ones
const function DeleteUnwanted()
	const beequips = Remotes.Cache().Beequips
	if not beequips then
		return
	end

	for _, list in { beequips.Storage, beequips.Inbox } do
		for _, entry in table.clone(list or {}) do
			if not is_unwanted(entry) then
				continue
			end

			const console = assert(State.Console)
			console.Log(string.format("Deleting %s (%.1f stars)", entry.T, entry.Q * STARS));

			(Remotes.Event :: any).BeequipEvent("Discard", { BeequipIDs = entry.IDs })
			task.wait(DELETE_DELAY)
		end
	end
end

return {
	STARS = STARS,
	GetOffers = GetOffers,
	Buy = Buy,
	DeleteUnwanted = DeleteUnwanted,
}
