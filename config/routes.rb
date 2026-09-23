# frozen_string_literal: true

# Mount onto Spree's engine so the helpers are available as
# spree.mollie_webhook_url / spree.mollie_return_url.
#
# The leading slash on the controller is essential: Spree::Core::Engine is an
# isolated engine, so a bare 'solidus_mollie/callbacks' would resolve to
# Spree::SolidusMollie::CallbacksController.
::Spree::Core::Engine.routes.draw do
  post '/mollie/webhook', to: '/solidus_mollie/callbacks#webhook', as: :mollie_webhook
  get '/mollie/return', to: '/solidus_mollie/callbacks#return', as: :mollie_return
end
