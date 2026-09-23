# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SolidusMollie::Frontend do
  let(:order) { Spree::Order.new(guest_token: 'tok123') }

  # Route proxies: a double only responds to what is stubbed, which mirrors
  # how RoutesProxy#respond_to? behaves for missing route helpers.
  def controller_with(main_app: {}, spree: {})
    double('controller', main_app: double('main_app', main_app), spree: double('spree', spree))
  end

  after { SolidusMollie.instance_variable_set(:@config, nil) }

  describe '.order_url' do
    it 'uses the starter frontend token order route when present' do
      controller = controller_with(main_app: {token_order_url: nil})
      expect(controller.main_app).to receive(:token_order_url).with(order, 'tok123')
        .and_return('https://shop/orders/R1/token/tok123')
      expect(described_class.order_url(controller, order)).to eq('https://shop/orders/R1/token/tok123')
    end

    it 'falls back to the legacy solidus_frontend order route' do
      controller = controller_with(spree: {order_url: nil})
      expect(controller.spree).to receive(:order_url).with(order, token: 'tok123')
        .and_return('https://shop/orders/R1?token=tok123')
      expect(described_class.order_url(controller, order)).to eq('https://shop/orders/R1?token=tok123')
    end

    it 'falls back to the root when neither frontend is present (headless)' do
      controller = controller_with(main_app: {root_path: '/'})
      expect(described_class.order_url(controller, order)).to eq('/')
    end

    it 'prefers a configured lambda' do
      SolidusMollie.configure { |c| c.order_url = ->(_ctrl, o) { "/custom/#{o.guest_token}" } }
      expect(described_class.order_url(controller_with, order)).to eq('/custom/tok123')
    end
  end

  describe '.payment_step_path' do
    it 'uses whichever route set has checkout_state_path' do
      controller = controller_with(spree: {checkout_state_path: nil})
      expect(controller.spree).to receive(:checkout_state_path).with(:payment).and_return('/checkout/payment')
      expect(described_class.payment_step_path(controller)).to eq('/checkout/payment')
    end

    it 'falls back to "/" when there is no checkout at all' do
      expect(described_class.payment_step_path(controller_with)).to eq('/')
    end
  end

  describe '.checkout_controller' do
    it 'returns nil when no storefront checkout controller is defined' do
      hide_const('CheckoutsController') if defined?(::CheckoutsController)
      hide_const('Spree::CheckoutController') if defined?(::Spree::CheckoutController)
      expect(described_class.checkout_controller).to be_nil
    end

    it 'finds the starter frontend controller' do
      stub_const('CheckoutsController', Class.new)
      expect(described_class.checkout_controller).to eq(CheckoutsController)
    end

    it 'can be disabled with config.checkout_controller = false' do
      stub_const('CheckoutsController', Class.new)
      SolidusMollie.configure { |c| c.checkout_controller = false }
      expect(described_class.checkout_controller).to be_nil
    end

    it 'honours an explicit class name' do
      stub_const('MyCheckout', Class.new)
      SolidusMollie.configure { |c| c.checkout_controller = 'MyCheckout' }
      expect(described_class.checkout_controller).to eq(MyCheckout)
    end
  end
end
