const OnChange = require("@s/core/config").OnChange
const PrintTimers = require("@s/features/planters/rewards").PrintTimers

OnChange("planters_rewards_print_timers", PrintTimers)
return nil
