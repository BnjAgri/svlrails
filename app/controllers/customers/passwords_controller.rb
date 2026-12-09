module Customers
  class PasswordsController < Devise::PasswordsController
    limit_public_requests to: 10, within: 15.minutes, name: :ip, only: :create
    limit_public_requests to: 3, within: 15.minutes, by: :rate_limit_email, name: :email, only: :create
  end
end
