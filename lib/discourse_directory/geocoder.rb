# frozen_string_literal: true

module DiscourseDirectory
  class Geocoder
    Coordinates = Data.define(:latitude, :longitude)

    ENDPOINT = "https://nominatim.openstreetmap.org/search"
    USER_AGENT = "discourse-directory (https://github.com/ducks/discourse-directory)"
    MAX_RESPONSE_SIZE = 256.kilobytes

    def coordinates(address)
      return if address.blank?

      uri = URI(ENDPOINT)
      uri.query = URI.encode_www_form(format: "jsonv2", limit: 1, q: address)
      body = fetch(uri.to_s)
      result = JSON.parse(body).first
      return if result.blank?

      latitude = Float(result.fetch("lat"))
      longitude = Float(result.fetch("lon"))
      return if !(-90..90).cover?(latitude) || !(-180..180).cover?(longitude)

      Coordinates.new(latitude:, longitude:)
    rescue JSON::ParserError, KeyError, ArgumentError
      nil
    end

    private

    def fetch(url)
      body = +""
      destination =
        FinalDestination.new(
          url,
          max_redirects: 2,
          headers: {
            "Accept" => "application/json",
            "User-Agent" => USER_AGENT,
          },
        )
      destination.get do |response, chunk, uri|
        raise "Geocoding request failed" if uri.blank? || !response.is_a?(Net::HTTPSuccess)

        body << chunk
        raise "Geocoding response was too large" if body.bytesize > MAX_RESPONSE_SIZE
      end
      raise "Geocoding response was empty" if body.blank?

      body
    end
  end
end
