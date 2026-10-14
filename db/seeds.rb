# Optional, one-time provisioning. Existing accounts are never updated or promoted.
email = ENV["INITIAL_ADMIN_EMAIL"].to_s.strip.downcase
password = ENV["INITIAL_ADMIN_PASSWORD"]

if email.blank? && password.blank?
  puts "Administrator provisioning skipped: set INITIAL_ADMIN_EMAIL and INITIAL_ADMIN_PASSWORD for initial creation."
elsif email.blank?
  raise ArgumentError, "INITIAL_ADMIN_EMAIL is required for administrator provisioning."
elsif User.where("lower(email) = ?", email).exists?
  puts "Account already exists; email, password and role left unchanged."
elsif password.blank?
  raise ArgumentError, "INITIAL_ADMIN_PASSWORD is required to create the initial administrator."
else
  User.create!(email: email, password: password, password_confirmation: password, admin: true)
  puts "Initial administrator created. Remove INITIAL_ADMIN_PASSWORD from the provisioning environment."
end
