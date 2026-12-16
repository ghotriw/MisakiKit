for i in 1 2 3; do
  for mode in apple offline; do
    xcrun devicectl device process launch --device "$DEVICE" --console "$BUNDLE_ID" "$mode"
    xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" --source Documents/$mode.json --destination "$mode-$i.json"
  done
done
