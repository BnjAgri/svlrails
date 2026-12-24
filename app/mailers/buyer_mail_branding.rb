module BuyerMailBranding
  private

  def attach_buyer_logo
    filename = "Logo_footer.png"
    attachments.inline[filename] = File.binread(Rails.root.join("app/assets/images/legacy", filename))
    @logo_url = attachments[filename].url
  end
end
