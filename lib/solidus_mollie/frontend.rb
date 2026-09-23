# frozen_string_literal: true

module SolidusMollie
  # Resolves the storefront-specific pieces of the Mollie flow. Solidus stores
  # come in three shapes and this module papers over the differences:
  #
  #   * the starter frontend copied into the host app (Solidus 3.2+): checkout
  #     lives in +CheckoutsController+ and order/checkout routes are main-app
  #     routes (+token_order_url+, +checkout_state_path+);
  #   * the legacy +solidus_frontend+ engine: +Spree::CheckoutController+ and
  #     +spree.order_url+ / +spree.checkout_state_path+;
  #   * headless / API stores: no checkout controller at all - the host app
  #     drives SolidusMollie::CreateOrderPayment itself.
  #
  # Every lookup can be overridden through SolidusMollie.config.
  module Frontend
    CHECKOUT_CONTROLLERS = %w[CheckoutsController Spree::CheckoutController].freeze

    module_function

    # The controller class to hook, or nil when there is none (headless).
    def checkout_controller
      configured = SolidusMollie.config.checkout_controller
      return nil if configured == false
      return configured.to_s.constantize if configured.present?

      CHECKOUT_CONTROLLERS.lazy.map(&:safe_constantize).find(&:itself)
    end

    # Where to send the buyer once they come back from Mollie.
    def order_url(controller, order)
      custom = SolidusMollie.config.order_url
      return custom.call(controller, order) if custom

      main = controller.main_app
      spree = controller.spree
      if main.respond_to?(:token_order_url)
        main.token_order_url(order, order.guest_token)
      elsif spree.respond_to?(:order_url)
        spree.order_url(order, token: order.guest_token)
      else
        root_path(controller)
      end
    end

    # Where to send the buyer if the Mollie payment could not be created.
    def payment_step_path(controller)
      custom = SolidusMollie.config.payment_step_path
      return custom.call(controller) if custom

      routes = [controller.main_app, controller.spree].find { |r| r.respond_to?(:checkout_state_path) }
      routes ? routes.checkout_state_path(:payment) : root_path(controller)
    end

    def root_path(controller)
      custom = SolidusMollie.config.root_path
      return custom.call(controller) if custom

      routes = [controller.main_app, controller.spree].find { |r| r.respond_to?(:root_path) }
      routes ? routes.root_path : '/'
    end
  end
end
