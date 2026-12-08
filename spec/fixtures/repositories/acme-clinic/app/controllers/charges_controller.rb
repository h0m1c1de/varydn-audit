class ChargesController < ApplicationController
  def create
    authorize :charge
    Stripe::Charge.create(amount: params[:amount], currency: "usd")
  end
end
