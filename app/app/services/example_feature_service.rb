class ExampleFeatureService
  def self.call(actor = nil)
    if Flipper.enabled?(:new_feature_flag, actor)
      "Option A: The new feature is enabled!"
    else
      "Option B: The old behavior is still here."
    end
  end
end
