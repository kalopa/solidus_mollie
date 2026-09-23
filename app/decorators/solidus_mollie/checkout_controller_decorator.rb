# frozen_string_literal: true

module SolidusMollie
  # Prepended to the storefront checkout controller (see SolidusMollie::Frontend
  # for which one). When the buyer places an order that is paying with Mollie,
  # they are redirected to Mollie's hosted checkout instead of the order being
  # completed synchronously; the webhook finishes the order later
  # (SolidusMollie::ProcessWebhook).
  #
  # Works with both the starter frontend (CheckoutsController#update) and the
  # legacy solidus_frontend (Spree::CheckoutController#update): both expose
  # +@order+, +params[:state]+ and the +spree+ route proxy.
  module CheckoutControllerDecorator
    def update
      return redirect_to_mollie if divert_to_mollie?

      super
    end

    private

    # Both frontends route "Place order" to update with params[:state] ==
    # 'confirm' (and set @order.state from it), so the param is the reliable
    # signal; an order that merely *is* in confirm must not be diverted while
    # the buyer is editing an earlier step.
    def divert_to_mollie?
      return false unless @order
      return false unless params[:state].to_s == 'confirm'

      mollie_payment.present?
    end

    # The Mollie payment to send the buyer off with. Normally the payment the
    # buyer created at the payment step (state +checkout+). If an earlier
    # attempt is still +pending+ (the buyer came back from Mollie without
    # paying and pressed "Place order" again) it is voided and replaced, so the
    # order can never complete against an unpaid Mollie payment.
    def mollie_payment
      return @mollie_payment if defined?(@mollie_payment)

      payments = @order.payments.select { |p| p.payment_method.is_a?(SolidusMollie::PaymentMethod) }
      @mollie_payment = payments.find(&:checkout?) || replace_pending_mollie_payment(payments.find(&:pending?))
    end

    def replace_pending_mollie_payment(pending)
      return nil unless pending

      pending.payment_method.try_void(pending) if pending.response_code.present?
      pending.void!
      @order.payments.create!(payment_method: pending.payment_method, amount: @order.total)
    end

    def redirect_to_mollie
      result = SolidusMollie::CreateOrderPayment.call(
        order: @order,
        payment: mollie_payment,
        redirect_url: spree.mollie_return_url(order_number: @order.number, token: @order.guest_token),
        webhook_url: spree.mollie_webhook_url
      )

      if result.success?
        redirect_to result.checkout_url, allow_other_host: true
      else
        flash[:error] = I18n.t('solidus_mollie.payment_error',
          message: result.error,
          default: "We couldn't start your Mollie payment.")
        redirect_to SolidusMollie::Frontend.payment_step_path(self)
      end
    end
  end
end
