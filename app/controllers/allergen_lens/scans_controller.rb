module AllergenLens
  # A demo page around AllergenLens.scan. Nothing is stored: the result is
  # rendered straight back and the photo goes when the request ends.
  class ScansController < ApplicationController
    def new
    end

    def create
      @text = params[:text].to_s
      @result = photo ? AllergenLens.scan(image: photo.tempfile.path) : AllergenLens.scan(text: @text)
      @text = @result.text
      render :new
    rescue InputError, OcrError => error
      @error = error.message
      render :new, status: :unprocessable_content
    end

    private
      def photo
        params[:photo] if params[:photo].respond_to?(:tempfile)
      end
  end
end
