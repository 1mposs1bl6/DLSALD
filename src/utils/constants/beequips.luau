--- By the names the game saves them with
const All = {
	"Autumn Sunhat",
	"Bandage",
	"Bang Snap",
	"Bead Lizard",
	"Beekeeper's Medal",
	"Beesmas Top",
	"Beesmas Tree Hat",
	"Beret",
	"Bottle Cap",
	"Bubble Light",
	"Camo Bandana",
	"Camphor Lip Balm",
	"Candy Ring",
	"Charm Bracelet",
	"Demon Talisman",
	"Electric Candle",
	"Elf Cap",
	"Festive Wreath",
	"Heroic Helm",
	"Horn Ornament",
	"Icicles",
	"Kazoo",
	"Lei",
	"Lump Of Coal",
	"Pan Lid",
	"Paper Angel",
	"Paperclip",
	"Peppermint Antennas",
	"Pinecone",
	"Pink Eraser",
	"Pink Shades",
	"Poinsettia",
	"Reindeer Antlers",
	"Rose Headband",
	"Single Mitten",
	"Six-Point Shuriken",
	"Smiley Sticker",
	"Snow Tiara",
	"Snowglobe",
	"Sweatband",
	"Thimble",
	"Thumbtack",
	"Toy Drum",
	"Warm Scarf",
	"Whistle",
}

--- Sold by Dapper Bear
const Shop = {
	"Autumn Sunhat",
	"Bandage",
	"Bang Snap",
	"Bead Lizard",
	"Beret",
	"Bottle Cap",
	"Camo Bandana",
	"Camphor Lip Balm",
	"Candy Ring",
	"Charm Bracelet",
	"Demon Talisman",
	"Kazoo",
	"Paperclip",
	"Pink Eraser",
	"Rose Headband",
	"Smiley Sticker",
	"Sweatband",
	"Thimble",
	"Thumbtack",
	"Whistle",
}

--- "Horn Ornament" is an older name
const DisplayNames: { [string]: string? } = {
	["Horn Ornament"] = "Toy Horn",
}

const function Key(name: string): string
	return (name:lower():gsub("[^%w]+", "_"))
end

return {
	All = All,
	Shop = Shop,
	DisplayNames = DisplayNames,
	Key = Key,
}
