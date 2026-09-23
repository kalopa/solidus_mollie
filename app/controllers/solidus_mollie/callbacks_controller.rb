# frozen_string_literal: true

module SolidusMollie
  # Handles the two requests Mollie sends us:
  #   * #webhook  - server-to-server POST with the payment id (source of truth)
  #   * #return   - the buyer's browser coming back from Mollie's hosted page
  #
  # Inherits from Spree::BaseController (solidus_core) rather than a storefront
  # controller so it loads regardless of which frontend the store uses.
  class CallbacksController < ::Spree::BaseController
    skip_before_action :verify_authenticity_token, only: :webhook

    # POST /mollie/webhook  (body: id=tr_xxxxx)
    def webhook
      SolidusMollie::ProcessWebhook.call(mollie_payment_id: params[:id])
      head :ok
    rescue SolidusMollie::ProcessWebhook::PaymentNotFound => e
      # 422 so Mollie retries (covers the rare webhook-before-persist race).
      Rails.logger.warn("[solidus_mollie] webhook payment not found: #{e.message}")
      head :unprocessable_entity
    rescue => e
      Rails.logger.error("[solidus_mollie] webhook error: #{e.message}")
      head :internal_server_error
    end

    # GET /mollie/return?order_number=R123&token=abc
    def return
      order = ::Spree::Order.find_by!(number: params[:order_number])
      raise ActiveRecord::RecordNotFound unless token_matches?(order)

      unless order.completed?
        flash[:notice] = I18n.t('solidus_mollie.confirming_payment',
          default: "Thanks! We're confirming your payment with Mollie.")
      end

      redirect_to SolidusMollie::Frontend.order_url(self, order)
    rescue ActiveRecord::RecordNotFound
      flash[:error] = I18n.t('solidus_mollie.order_not_found', default: 'Order not found.')
      redirect_to SolidusMollie::Frontend.root_path(self)
    end

    private

    # The guest token is what lets the buyer see their order page, so the
    # return URL must carry the right one. Never fall through on a blank token.
    def token_matches?(order)
      token = params[:token].to_s
      token.present? && order.guest_token.present? &&
        ActiveSupport::SecurityUtils.secure_compare(token, order.guest_token.to_s)
    end
  end
end
