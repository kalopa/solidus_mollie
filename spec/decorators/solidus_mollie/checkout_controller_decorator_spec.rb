# frozen_string_literal: true

require 'spec_helper'

# The decorator is exercised against a minimal stand-in for a storefront
# checkout controller (starter frontend or legacy), since the dummy app has
# neither. It only relies on @order, params, spree, flash and redirect_to.
RSpec.describe SolidusMollie::CheckoutControllerDecorator do
  let(:base_controller) do
    Class.new do
      attr_reader :redirected_to, :redirect_options, :flash, :params, :spree

      def initialize(order, state:)
        @order = order
        @params = ActiveSupport::HashWithIndifferentAccess.new(state: state)
        @flash = {}
        @spree = Struct.new(:x) do
          def mollie_return_url(**opts) = "https://shop.test/mollie/return?#{opts.to_query}"
          def mollie_webhook_url = 'https://shop.test/mollie/webhook'
        end.new(nil)
        @super_called = false
      end

      def update
        @super_called = true
      end

      def super_called? = @super_called

      def redirect_to(target, **options)
        @redirected_to = target
        @redirect_options = options
      end
    end
  end

  let(:controller_class) { Class.new(base_controller) { prepend SolidusMollie::CheckoutControllerDecorator } }
  let(:payment_method) { create(:mollie_payment_method) }
  let(:order) { create(:order_with_line_items, state: 'confirm') }

  def add_mollie_payment(state: 'checkout')
    order.payments.create!(payment_method: payment_method, amount: order.total, state: state)
  end

  context 'at the confirm step with a Mollie payment' do
    it 'redirects to the Mollie checkout instead of completing the order' do
      payment = add_mollie_payment
      stub_mollie_create(id: 'tr_abc', checkout_url: 'https://mollie.test/checkout/abc')

      controller = controller_class.new(order, state: 'confirm')
      controller.update

      expect(controller.super_called?).to be(false)
      expect(controller.redirected_to).to eq('https://mollie.test/checkout/abc')
      expect(controller.redirect_options).to eq(allow_other_host: true)
      expect(payment.reload).to be_pending
      expect(payment.response_code).to eq('tr_abc')
      expect(order.reload).not_to be_completed
    end

    it 'voids a stale pending Mollie payment and starts a fresh one' do
      stale = add_mollie_payment(state: 'pending')
      stale.update!(response_code: 'tr_old', source: create(:mollie_source, payment_method: payment_method,
        mollie_payment_id: 'tr_old'))
      client = stub_mollie_client(
        create: fake_mollie_payment(id: 'tr_new', checkout_url: 'https://mollie.test/checkout/new')
      )
      allow(payment_method).to receive(:try_void).and_return(false)

      controller_class.new(order, state: 'confirm').update

      expect(stale.reload).to be_void
      fresh = order.payments.reload.find { |p| p.response_code == 'tr_new' }
      expect(fresh).to be_pending
      expect(client).to have_received(:create_payment).once
    end

    it 'sends the buyer back to the payment step when Mollie rejects the payment' do
      add_mollie_payment
      client = instance_double(SolidusMollie::Client)
      allow(client).to receive(:create_payment).and_raise(Mollie::Exception, 'boom')
      allow_any_instance_of(SolidusMollie::PaymentMethod).to receive(:client).and_return(client)
      allow(SolidusMollie::Frontend).to receive(:payment_step_path).and_return('/checkout/payment')

      controller = controller_class.new(order, state: 'confirm')
      controller.update

      expect(controller.redirected_to).to eq('/checkout/payment')
      expect(controller.flash[:error]).to include('boom')
    end
  end

  it 'lets the normal flow run when the order is not at confirm' do
    add_mollie_payment
    controller = controller_class.new(order, state: 'payment')
    controller.update
    expect(controller.super_called?).to be(true)
  end

  it 'lets the normal flow run when the order is not paying with Mollie' do
    order.payments.create!(payment_method: create(:check_payment_method), amount: order.total)
    controller = controller_class.new(order, state: 'confirm')
    controller.update
    expect(controller.super_called?).to be(true)
  end
end
