class StripeSandboxNotification < ApplicationRecord
  belongs_to :stripe_sandbox_run
  validates :notification, :identity, presence: true
end
