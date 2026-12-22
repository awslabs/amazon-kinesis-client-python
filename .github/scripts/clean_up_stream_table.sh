#!/bin/bash
FAILED=0

# Delete stream
if aws kinesis describe-stream --stream-name $STREAM_NAME &>/dev/null; then
  echo "Deleting stream $STREAM_NAME"
  for i in {1..10}; do
    aws kinesis delete-stream --stream-name $STREAM_NAME && break
    if [ $i -eq 10 ]; then echo "Failed to delete stream $STREAM_NAME"; FAILED=1; break; fi
    echo "Stream deletion failed, attempt $i/10. Retrying Stream deletion in $((i * 3))s" && sleep $((i * 3))
  done
else
  echo "Stream $STREAM_NAME does not exist and does not need to be cleaned up"
fi

# Delete table
delete_table() {
  table_name=$1
  if aws dynamodb describe-table --table-name $table_name &>/dev/null; then
    # DynamoDB rejects DeleteTable while an index is still being created
    for i in {1..20}; do
      INDEX_STATUS=$(aws dynamodb describe-table --table-name $table_name --query "Table.GlobalSecondaryIndexes[].IndexStatus" --output text)
      [[ "$INDEX_STATUS" =~ CREATING|UPDATING|DELETING ]] || break
      echo "Waiting for indexes on $table_name to finish ($INDEX_STATUS), attempt $i/20. Checking again in 30s"
      sleep 30
    done
    echo "Deleting table $table_name"
    for i in {1..10}; do
      aws dynamodb delete-table --table-name $table_name && break
      if [ $i -eq 10 ]; then echo "Failed to delete table $table_name"; FAILED=1; break; fi
      echo "Table deletion failed, attempt $i/10. Retrying DynamoDB Table deletion in $((i * 3))s" && sleep $((i * 3))
    done
  else
    echo "Table $table_name does not exist and does not need to be cleaned up"
  fi
}

# Delete all tables
for SUFFIX in "" "-CoordinatorState" "-WorkerMetricStats"; do
  delete_table "$APP_NAME$SUFFIX"
done

exit $FAILED
