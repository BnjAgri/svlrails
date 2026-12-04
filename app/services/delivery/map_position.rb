module Delivery
  # Optional display data, kept separate from signed addresses and choices.
  module MapPosition
    def self.read(value)
      return unless value.is_a?(Hash)

      latitude = value["latitude"]
      longitude = value["longitude"]
      if latitude.is_a?(Numeric) && latitude.between?(-90, 90) &&
          longitude.is_a?(Numeric) && longitude.between?(-180, 180)
        { "latitude" => latitude.to_f, "longitude" => longitude.to_f }
      end
    end
  end
end
