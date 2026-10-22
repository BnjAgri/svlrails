raise "Rails test only" unless Rails.env.test?

module SendcloudLabelUi
  class << self
    attr_accessor :service

    def with_service(service)
      raise "Rails test only" unless Rails.env.test?
      self.service = service
      yield
    ensure
      self.service = nil
    end
  end

  module Renderer
    private

    def label_test_enabled?
      Rails.env.test? && SendcloudLabelUi.service.present?
    end

    def label_service
      return super unless Rails.env.test? && SendcloudLabelUi.service
      SendcloudLabelUi.service
    end
  end
end
Admin::OrdersController.prepend(SendcloudLabelUi::Renderer)
