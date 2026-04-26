# AUTHOR:    Andy Gee
# DESC:      Detects grid power restoration by counting visible WiFi networks. During an outage
#            most neighbour APs go dark; when power returns the visible SSID count climbs back up.
#            When the count crosses a threshold a webhook is fired (latched, so it only fires once
#            per restoration event) so downstream automation can react.
# KEYWORDS:  power, outage, wireless, scan, webhook, latch, ros6, ros7

:global powerRestoredFired
:if ([:typeof $powerRestoredFired] = "nothing") do={ :set powerRestoredFired "no" }

# Configuration
:local wifiInterface "wlan1"
:local powerThreshold 4
:local webhookUrl "https://examples.com/telegram-send/?name=electric&status=up&auth=1234567890"

# Remember current state so we can restore it after the scan
:local wasDisabled [/interface/wireless/get $wifiInterface disabled]

# Wake the radio if it is currently disabled
:if ($wasDisabled = true) do={
  :log info "Enabling $wifiInterface for scan"
  /interface/wireless/set $wifiInterface disabled=no
  :delay 5
}

# Run the scan and count visible SSIDs
:local currentCount 0
:do {
  :local scanResult [/interface/wireless/scan $wifiInterface duration=5 as-value]
  :set currentCount [:len $scanResult]
  :log info "WiFi scan: found $currentCount networks"
} on-error={
  :log error "Scan failed on $wifiInterface"
}

# Restore the original state of the radio
:if ($wasDisabled = true) do={
  /interface/wireless/set $wifiInterface disabled=yes
}

# Threshold crossed - fire webhook once, latched until count drops back below threshold
:if ($currentCount >= $powerThreshold) do={
  :if ($powerRestoredFired = "no") do={
    :log warning "Power likely restored - $currentCount networks, firing webhook"
    :do {
      /tool/fetch url=$webhookUrl http-method=post \
        http-data="{\"event\":\"power_restored\",\"networks\":$currentCount}" \
        http-header-field="Content-Type: application/json" \
        output=none
      :set powerRestoredFired "yes"
    } on-error={ :log error "Webhook fetch failed" }
  }
} else={
  # Below threshold - reset the latch so the next restoration event can fire
  :if ($powerRestoredFired = "yes") do={
    :log info "Count dropped to $currentCount - resetting latch"
    :set powerRestoredFired "no"
  }
}
