#!/bin/bash
set -e
set -o pipefail
chmod +x .github/resources/github_workflow.properties
chmod +x samples/sample_kclpy_app.py
if [[ "$RUNNER_OS" == "macOS" ]]; then
  brew install coreutils
  TIMEOUT=gtimeout
elif [[ "$RUNNER_OS" == "Linux" || "$RUNNER_OS" == "Windows" ]]; then
  TIMEOUT=timeout
else
  echo "Unknown OS: $RUNNER_OS"
  exit 1
fi
LOG_FILE="$PWD/kcl_output.log"
KCL_COMMAND=$(amazon_kclpy_helper.py --print_command --java $(which java) --properties .github/resources/github_workflow.properties)
$TIMEOUT $RUN_TIME_SECONDS $KCL_COMMAND > "$LOG_FILE" 2>&1 &
KCL_PID=$!

# Stop the KCL once it has written a checkpoint. RUN_TIME_SECONDS stays as the upper limit
STOPPED_EARLY=false
SECONDS=0
while kill -0 $KCL_PID 2>/dev/null; do
  sleep 30
  NUM_CHECKPOINTS_FOUND=$(aws dynamodb scan --table-name $APP_NAME --select "COUNT" --filter-expression "attribute_exists(checkpoint) AND checkpoint <> :trim_horizon" --expression-attribute-values '{":trim_horizon": {"S": "TRIM_HORIZON"}}' --query "Count" --output text 2>/dev/null || echo "0")
  if [ "$NUM_CHECKPOINTS_FOUND" -gt 0 ]; then
    echo "Found a checkpoint after ${SECONDS}s, stopping the KCL"
    STOPPED_EARLY=true
    kill -TERM $KCL_PID 2>/dev/null || true
    break
  fi
  echo "No checkpoint yet after ${SECONDS}s"
done
KCL_STATUS=0
wait $KCL_PID || KCL_STATUS=$?

echo "::group::KCL output"
cat "$LOG_FILE"
echo "::endgroup::"
echo "==========ERROR LOGS=========="
grep -i error "$LOG_FILE" || echo "No errors found in logs"
if [[ "$STOPPED_EARLY" == "false" && $KCL_STATUS -ne 0 && $KCL_STATUS -ne 124 ]]; then
  echo "KCL exited with status $KCL_STATUS"
  exit $KCL_STATUS
fi
