# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Mollie callbacks', type: :request do
  describe 'POST /mollie/webhook' do
    it 'hands the id to ProcessWebhook and returns 200 on success' do
      expect(SolidusMollie::ProcessWebhook).to receive(:call).with(mollie_payment_id: 'tr_abc')

      post '/mollie/webhook', params: {id: 'tr_abc'}
      expect(response).to have_http_status(:ok)
    end

    it 'returns 422 for an unknown payment so Mollie retries' do
      allow(SolidusMollie::ProcessWebhook).to receive(:call)
        .and_raise(SolidusMollie::ProcessWebhook::PaymentNotFound)

      post '/mollie/webhook', params: {id: 'tr_missing'}
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'returns 500 (and does not raise) on unexpected errors' do
      allow(SolidusMollie::ProcessWebhook).to receive(:call).and_raise(RuntimeError, 'mollie down')

      post '/mollie/webhook', params: {id: 'tr_abc'}
      expect(response).to have_http_status(:internal_server_error)
    end
  end

  describe 'GET /mollie/return' do
    let(:order) { create(:completed_order_with_totals) }

    before do
      # The dummy app has no storefront, so the frontend adapter's fallbacks
      # would land on "/". Pin the order page so the redirect is observable.
      allow(SolidusMollie::Frontend).to receive(:order_url)
        .with(kind_of(ActionController::Base), order).and_return("/orders/#{order.number}")
      allow(SolidusMollie::Frontend).to receive(:root_path).and_return('/')
    end

    it 'redirects the buyer to their order page' do
      get '/mollie/return', params: {order_number: order.number, token: order.guest_token}
      expect(response).to redirect_to("/orders/#{order.number}")
    end

    it 'rejects a mismatched token' do
      get '/mollie/return', params: {order_number: order.number, token: 'wrong'}
      expect(response).to redirect_to('/')
    end

    it 'rejects a missing token' do
      get '/mollie/return', params: {order_number: order.number}
      expect(response).to redirect_to('/')
    end

    it 'rejects an unknown order' do
      get '/mollie/return', params: {order_number: 'R-nope', token: 'x'}
      expect(response).to redirect_to('/')
    end
  end
end
