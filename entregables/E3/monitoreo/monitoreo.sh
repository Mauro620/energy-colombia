#!/usr/bin/env bash
# Monitoreo de la instancia RDS (Entrega 3): metricas de CloudWatch de las ultimas HORAS (por defecto 6) + estadisticas del motor
# (sql/07_monitoreo 071, 073 y 074) ejecutadas contra RDS. Solo lectura. Guarda evidencias/E3/monitoreo_rds_<fecha>.log
# Uso: bash infra/aws/monitoreo.sh [horas]
. "$(dirname "$0")/_comun.sh"
HORAS="${1:-6}"
mkdir -p evidencias/E3
exec > >(tee "evidencias/E3/monitoreo_rds_$(date +%Y%m%d_%H%M%S).log") 2>&1
cargar_rds

echo "# Monitoreo RDS $RDS_ID $(date -Is)"
aws rds describe-db-instances --db-instance-identifier "$RDS_ID" \
  --query 'DBInstances[0].{estado:DBInstanceStatus,clase:DBInstanceClass,motor:EngineVersion,almacenamiento_gb:AllocatedStorage,multi_az:MultiAZ,performance_insights:PerformanceInsightsEnabled}' --output table

ini="$(date -u -d "-$HORAS hours" +%FT%TZ)"; fin="$(date -u +%FT%TZ)"
echo; echo "=== CloudWatch (AWS/RDS), ultimas $HORAS horas, periodo de 5 min"
printf '%-24s %-8s %12s %12s %12s %12s\n' metrica unidad promedio maximo minimo ultimo
# metrica:unidad:divisor  (se convierte a una unidad legible)
for m in CPUUtilization:%:1 CPUCreditBalance:creditos:1 DatabaseConnections:conexiones:1 FreeableMemory:MB:1048576 FreeStorageSpace:GB:1073741824 \
         ReadIOPS:iops:1 WriteIOPS:iops:1 ReadLatency:ms:0.001 WriteLatency:ms:0.001 SwapUsage:MB:1048576; do
  IFS=: read -r nombre unidad div <<<"$m"
  aws cloudwatch get-metric-statistics --namespace AWS/RDS --metric-name "$nombre" --dimensions Name=DBInstanceIdentifier,Value="$RDS_ID" \
    --start-time "$ini" --end-time "$fin" --period 300 --statistics Average Maximum Minimum --output json |
  jq -r --arg n "$nombre" --arg u "$unidad" --argjson d "$div" '(.Datapoints | sort_by(.Timestamp)) as $p
    | if ($p|length)==0 then "\($n)\t\($u)\t-\t-\t-\t-" else
      "\($n)\t\($u)\t\(([$p[].Average]|add/length)/$d)\t\(([$p[].Maximum]|max)/$d)\t\(([$p[].Minimum]|min)/$d)\t\($p[-1].Average/$d)" end' |
  awk -F'\t' '{ if ($3=="-") printf "%-24s %-8s %12s %12s %12s %12s\n",$1,$2,$3,$4,$5,$6; else printf "%-24s %-8s %12.2f %12.2f %12.2f %12.2f\n",$1,$2,$3,$4,$5,$6 }'
done

echo; echo "=== Motor: sesiones y estadisticas de la base (RDS)"
# Sin esta prueba, si la IP no esta en allowed_cidrs el cliente espera sin fin (el security group descarta los paquetes)
if ! timeout 8 bash -c "exec 3<>/dev/tcp/$RDS_HOST/$RDS_PORT" 2>/dev/null; then
  echo "RDS no alcanzable desde esta IP. Agregue la IP actual (bash infra/aws/mi_ip.sh) a allowed_cidrs en infra/terraform/terraform.tfvars y ejecute terraform apply."
  exit 1
fi
for f in 071_sesiones 073_estadisticas_bd 074_consultas_lentas; do rds_psql < "sql/07_monitoreo/$f.sql"; done
