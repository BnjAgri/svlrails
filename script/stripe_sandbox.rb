# Invoke with bin/rails runner script/stripe_sandbox.rb ACTION [REFERENCE].
# No secrets, raw events or SDK exception messages are printed.
begin
  StripeSandboxAccess.environment!
  action, reference = ARGV
  unless %w[prepare status emit cancel archive].include?(action)
    abort "Usage: prepare | status REFERENCE | emit REFERENCE | cancel REFERENCE | archive REFERENCE"
  end
  if action == "prepare"
    expected = "SANDBOX #{ENV.fetch('SVL_STRIPE_SANDBOX_ACCOUNT')}"
    puts "Création LOCALE synthétique. Saisir exactement : #{expected}"
    bench = StripeSandboxBench.prepare!(confirmation: $stdin.gets.to_s.chomp)
    puts JSON.pretty_generate(bench.status)
  else
    bench = StripeSandboxBench.new(StripeSandboxRun.find_by!(reference: reference))
    if action == "status"
      puts JSON.pretty_generate(bench.status)
    else
      verb = { "emit" => "CREATE", "cancel" => "EXPIRE", "archive" => "ARCHIVE" }.fetch(action)
      puts "#{action}: #{reference}. Saisir exactement : #{verb} #{reference}"
      confirmation = $stdin.gets.to_s.chomp
      case action
      when "emit" then puts bench.emit!(confirmation: confirmation)
      when "cancel" then bench.cancel!(confirmation: confirmation)
      when "archive" then bench.archive!(confirmation: confirmation)
      end
      puts JSON.pretty_generate(bench.status) unless action == "emit"
    end
  end
rescue StandardError => error
  warn "Recette interrompue (#{error.class.name}). Vérifier le statut local et rapprocher les références ; aucun nouvel essai automatique."
  exit 1
end
