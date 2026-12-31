AllergenLens::Engine.routes.draw do
  root "scans#new"
  resource :scan, only: :create
end
