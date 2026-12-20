# frozen_string_literal: true

module DiscourseDirectory
  # Site-wide pause for Instagram sync. When Instagram refuses this server
  # (a login wall, 401/403/429), every remaining request would fail the same
  # way and make the block last longer, so syncing stops: one day after the
  # first refusal, doubling up to a week while refusals continue. A
  # successful sync clears it.
  module InstagramSyncPause
    STORE_KEY = "instagram_sync_pause"
    MAX_PAUSE = 7.days

    def self.paused?
      (until_time = paused_until).present? && until_time > Time.zone.now
    end

    def self.paused_until
      Time.zone.parse(state["until"].to_s) if state["until"].present?
    end

    def self.reason
      state["reason"]
    end

    def self.trip!(reason)
      trips = state["trips"].to_i + 1
      duration = [1.day * (2**(trips - 1)), MAX_PAUSE].min
      PluginStore.set(
        PLUGIN_NAME,
        STORE_KEY,
        { "until" => (Time.zone.now + duration).iso8601(6), "reason" => reason, "trips" => trips },
      )
    end

    def self.clear!
      PluginStore.remove(PLUGIN_NAME, STORE_KEY) if state.present?
    end

    def self.state
      PluginStore.get(PLUGIN_NAME, STORE_KEY) || {}
    end
  end
end
