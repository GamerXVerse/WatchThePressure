# Recording example data

`BPRecordingSamples.json` is the source fixture for the iOS recording sequence.
It contains invented readings; do not put patient data in this file. Runtime
distribution is a bundled copy, so recordings work offline. No backend endpoint
is deployed and no networking is required for the sequence.

After editing the source fixture, update the iOS resource from the project root:

```sh
cp backend/recording/BPRecordingSamples.json WatchThePressure/Features/Recording/BPRecordingSamples.json
```

The first sample is immediate; subsequent samples arrive at the configured
interval while recording is active in the foreground. The current sequence is
Medium → High → Medium → Low → Medium. High and Low pause the session for
acknowledgment; Home then offers Resume Recording. These classifications come
from the bundled XGBoost model, not stored classifications in the fixture.
