class User < ApplicationRecord
  # Email-based recovery and confirmation are deferred until mailers are configured.
  devise :database_authenticatable, :registerable, :rememberable, :validatable
end
