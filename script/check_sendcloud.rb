# Run explicitly: SENDCLOUD_READ_ONLY_CHECK=1 bin/rails runner script/check_sendcloud.rb
# Not part of the Rails suite. Never creates a shipment, label or priced quote.
unless ENV["SENDCLOUD_READ_ONLY_CHECK"] == "1"
  abort "Contrôle non lancé. Utiliser explicitement SENDCLOUD_READ_ONLY_CHECK=1."
end

configuration = Delivery::SendcloudConfiguration.load
unless configuration.configured?
  abort "Sendcloud : identifiants absents. Aucun appel externe effectué."
end

begin
  profile = ENV["SENDCLOUD_DIAGNOSTIC_PROFILE"].presence
  if profile
    abort "Profil de diagnostic inconnu. Aucun appel externe effectué." unless profile == Delivery::SendcloudParcelDiagnostic::PROFILE_NAME
    result = Delivery::SendcloudParcelDiagnostic.new(configuration: configuration).call(
      from_postcode: ENV["SENDCLOUD_DIAGNOSTIC_FROM_POSTCODE"].presence || configuration.sender_postcode,
      from_city: ENV["SENDCLOUD_DIAGNOSTIC_FROM_CITY"].presence || configuration.sender_city,
      to_postcode: ENV["SENDCLOUD_DIAGNOSTIC_TO_POSTCODE"], to_city: ENV["SENDCLOUD_DIAGNOSTIC_TO_CITY"])
  else
    result = Delivery::SendcloudRelay.new(configuration: configuration).diagnostics
  end
  puts JSON.generate(result)
  puts "Lecture seule : aucune expédition, étiquette ou tarification demandée. La sélection exige un colis validé."
rescue Delivery::Preparation::Error => error
  warn "Sendcloud : #{error.code}. #{error.message}"
  exit 1
end
