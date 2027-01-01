--- Upgrades Robo Bear sells during the challenge, from ReplicatedStorage.RBCUpgrades
type Upgrade = {
	Name: string,
	Max: number,
}

const List: { Upgrade } = {
	{ Name = "Bluetooth", Max = 1 },
	{ Name = "Bruteforce", Max = 1 },
	{ Name = "Codec", Max = 1 },
	{ Name = "Corrupt", Max = 1 },
	{ Name = "Fluid Simulation", Max = 1 },
	{ Name = "Multi-Core", Max = 1 },
	{ Name = "Optimize", Max = 25 },
	{ Name = "Overclock", Max = 1 },
	{ Name = "Pseudo-RNG", Max = 1 },
	{ Name = "Reboot", Max = 1 },
	{ Name = "Stack Overflow", Max = 1 },
	{ Name = "The Cloud", Max = 3 },
	{ Name = "Wifi", Max = 10 },
	{ Name = "Autocomplete", Max = 1 },
	{ Name = "Bandwidth", Max = 1 },
	{ Name = "Base-15", Max = 10 },
	{ Name = "beeBay", Max = 1 },
	{ Name = "Client-Side", Max = 1 },
	{ Name = "DDoS", Max = 1 },
	{ Name = "Demarcate", Max = 1 },
	{ Name = "F5", Max = 1 },
	{ Name = "Fission", Max = 1 },
	{ Name = "FOV", Max = 1 },
	{ Name = "Furnace", Max = 1 },
	{ Name = "HDD", Max = 1 },
	{ Name = "Inject", Max = 1 },
	{ Name = "Invert", Max = 1 },
	{ Name = "Malware", Max = 3 },
	{ Name = "Network", Max = 1 },
	{ Name = "NFT", Max = 1 },
	{ Name = "Normalize", Max = 1 },
	{ Name = "Pop-Up", Max = 1 },
	{ Name = "Proxy", Max = 1 },
	{ Name = "Refactor", Max = 10 },
	{ Name = "Respec: Blue", Max = 2 },
	{ Name = "Respec: Red", Max = 2 },
	{ Name = "Respec: White", Max = 2 },
	{ Name = "RGB", Max = 1 },
	{ Name = "Synchronize", Max = 1 },
	{ Name = "Torrent", Max = 1 },
	{ Name = "Trojan", Max = 10 },
	{ Name = "Virtual Pet", Max = 1 },
	{ Name = "White Noise", Max = 1 },
	{ Name = "APM", Max = 1 },
	{ Name = "Blue Screen", Max = 1 },
	{ Name = "Commit", Max = 2 },
	{ Name = "Crypto", Max = 3 },
	{ Name = "Dynamo", Max = 10 },
	{ Name = "Equalize", Max = 1 },
	{ Name = "Expansion", Max = 100 },
	{ Name = "GPU", Max = 3 },
	{ Name = "Monetize", Max = 1 },
	{ Name = "Multithread", Max = 1 },
	{ Name = "Nullify", Max = 2 },
	{ Name = "Outsource", Max = 3 },
	{ Name = "RAM", Max = 10 },
	{ Name = "Router", Max = 10 },
	{ Name = "Saturate", Max = 3 },
	{ Name = "SSD: Blue", Max = 3 },
	{ Name = "SSD: Red", Max = 3 },
	{ Name = "SSD: White", Max = 3 },
	{ Name = "Subscribe", Max = 1 },
	{ Name = "Virus", Max = 3 },
	{ Name = "VPN", Max = 3 },
	{ Name = "Botnet", Max = 1 },
	{ Name = "Credit", Max = 3 },
	{ Name = "Defragment", Max = 10 },
	{ Name = "Homepage", Max = 10 },
	{ Name = "Iterate", Max = 100 },
	{ Name = "Overfit: Blue", Max = 10 },
	{ Name = "Overfit: Red", Max = 10 },
	{ Name = "Overfit: White", Max = 10 },
	{ Name = "Sharpen", Max = 10 },
}

const MAX_ROUND = 25
const Rounds: { string } = {}
for i = 1, MAX_ROUND do
	Rounds[i] = `Round {i}`
end

const function ConfigPrefix(name: string): string
	return "rbc_upgrade_" .. string.gsub(string.lower(name), "[^%w]", "")
end

return {
	List = List,
	Rounds = Rounds,
	ConfigPrefix = ConfigPrefix,
}
