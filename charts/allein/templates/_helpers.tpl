{{- define "allein.fullname" -}}
{{- if contains .Chart.Name .Release.Name }}{{ .Release.Name | trunc 40 | trimSuffix "-" }}{{ else }}{{ printf "%s-%s" (.Release.Name | trunc 30 | trimSuffix "-") .Chart.Name }}{{ end }}
{{- end }}

{{/* The default follows the application namespace, so two installations never share one. */}}
{{- define "allein.sandboxNamespace" -}}
{{ .Values.sandbox.namespace | default (printf "%s-sandbox" .Release.Namespace) }}
{{- end }}

{{- define "allein.version" -}}
{{ .Values.image.tag | default .Chart.AppVersion }}
{{- end }}

{{- define "allein.selectorLabels" -}}
app.kubernetes.io/name: {{ .root.Chart.Name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{- define "allein.labels" -}}
{{ include "allein.selectorLabels" . }}
app.kubernetes.io/version: {{ include "allein.version" .root | quote }}
app.kubernetes.io/managed-by: {{ .root.Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .root.Chart.Name .root.Chart.Version | replace "+" "_" }}
{{- end }}

{{/* Order for Argo CD: namespace -3, base resources -2, jobs -1, application 0. */}}
{{- define "allein.wave" -}}
argocd.argoproj.io/sync-wave: {{ . | quote }}
{{- end }}

{{- define "allein.image" -}}
{{ .root.Values.image.registry }}/{{ .name }}:{{ include "allein.version" .root }}
{{- end }}

{{- define "allein.pullSecrets" -}}
{{- with .Values.image.pullSecrets }}
imagePullSecrets:
  {{- range . }}
  - name: {{ . }}
  {{- end }}
{{- end }}
{{- end }}

{{- define "allein.podSecurity" -}}
runAsNonRoot: true
seccompProfile: {type: RuntimeDefault}
{{- end }}

{{- define "allein.containerSecurity" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
capabilities: {drop: [ALL]}
{{- end }}

{{/* Spreads the pods of a component over nodes where that is possible. */}}
{{- define "allein.spread" -}}
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: ScheduleAnyway
    labelSelector:
      matchLabels: {{ include "allein.selectorLabels" . | nindent 8 }}
{{- end }}

{{/* Lets a node drain stop only one pod of a component at a time. */}}
{{- define "allein.disruptionBudget" -}}
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ include "allein.fullname" .root }}-{{ .component }}
  namespace: {{ .root.Release.Namespace }}
  labels: {{ include "allein.labels" . | nindent 4 }}
spec:
  maxUnavailable: 1
  selector:
    matchLabels: {{ include "allein.selectorLabels" . | nindent 6 }}
{{- end }}

{{- define "allein.placement" -}}
{{- with .Values.nodeSelector }}
nodeSelector: {{ toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.tolerations }}
tolerations: {{ toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.affinity }}
affinity: {{ toYaml . | nindent 2 }}
{{- end }}
{{- end }}

{{/* The settings file that all server components read. It contains no credentials. */}}
{{- define "allein.config" -}}
{{- $v := .Values -}}
{{- $sandbox := omit $v.sandbox "createNamespace" "image" }}
{{- $_ := set $sandbox "namespace" (include "allein.sandboxNamespace" .) }}
{{- $_ := set $sandbox "image" ($v.sandbox.image | default (include "allein.image" (dict "root" . "name" "allein-sandbox"))) }}
{{- $_ := set $sandbox "imagePullPolicy" $v.image.pullPolicy }}
{{- $_ := set $sandbox "imagePullSecrets" $v.image.pullSecrets }}
{{- $_ := set $sandbox "modelGatewayService" (printf "%s-model-gateway" (include "allein.fullname" .)) }}
{{- toYaml (dict
  "publicUrl" $v.publicUrl
  "objectStorage" (pick $v.objectStorage "endpoint" "region" "bucket")
  "oidc" (pick $v.oidc "provider" "issuer" "clientId")
  "model" (dict "provider" $v.model.provider "vertex" (pick $v.model.vertex "project" "location"))
  "apiFilesUrl" (printf "http://%s-api:8081" (include "allein.fullname" .))
  "fileAdapter" $v.fileGateway.adapter
  "sandbox" $sandbox
  "retention" $v.retention
  "loginSession" $v.loginSession
  "limits" $v.limits
  "telemetry" $v.telemetry
) }}
{{- end }}

{{- define "allein.secretEnv" -}}
- name: {{ .name }}
  valueFrom:
    secretKeyRef: {name: {{ .secret }}, key: {{ .key }}}
{{- end }}

{{/* Credentials for a server component. "credentials" lists what it may use. */}}
{{- define "allein.credentials" -}}
{{- $v := .root.Values }}
{{- if has "database" .credentials }}
{{ include "allein.secretEnv" (dict "name" "DATABASE_URI" "secret" $v.database.existingSecret "key" $v.database.uriKey) }}
{{- end }}
{{- if has "objectStorage" .credentials }}
{{ include "allein.secretEnv" (dict "name" "AWS_ACCESS_KEY_ID" "secret" $v.objectStorage.existingSecret "key" $v.objectStorage.accessKeyIdKey) }}
{{ include "allein.secretEnv" (dict "name" "AWS_SECRET_ACCESS_KEY" "secret" $v.objectStorage.existingSecret "key" $v.objectStorage.secretAccessKeyKey) }}
{{- end }}
{{- if has "oidc" .credentials }}
{{ include "allein.secretEnv" (dict "name" "OIDC_CLIENT_SECRET" "secret" $v.oidc.existingSecret "key" $v.oidc.clientSecretKey) }}
{{- end }}
{{- if and (has "model" .credentials) (eq $v.model.provider "gemini") }}
{{ include "allein.secretEnv" (dict "name" "GEMINI_API_KEY" "secret" $v.model.gemini.existingSecret "key" $v.model.gemini.apiKeyKey) }}
{{- end }}
{{- end }}
