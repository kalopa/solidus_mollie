# frozen_string_literal: true

module SolidusMollie
  # Global settings. Everything here has a sensible default that is detected
  # from the host application, so most stores never need to touch it:
  #
  #   SolidusMollie.configure do |config|
  #     config.checkout_controller = 'MyCheckoutController'
  #     config.order_url = ->(controller, order) { controller.main_app.my_order_url(order) }
  #   end
  class Configuration
    # Name of the storefront controller whose #update action places the order
    # at the confirm step. nil = auto-detect (see SolidusMollie::Frontend).
    # Set to false to disable the override entirely (headless stores).
    attr_accessor :checkout_controller

    # Optional lambdas, each called with (controller, order) / (controller),
    # returning where the buyer should be sent. nil = auto-detect.
    attr_accessor :order_url, :payment_step_path, :root_path
  end

  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield config
    end
  end
end
