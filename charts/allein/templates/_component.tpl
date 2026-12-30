{{/*
Deployment of one server component.
  root         the chart's context
  role         argument for the program, also the name of the component
  values       replicas and resources
  credentials  see allein.credentials
  account      name of its own service account, if it needs one
  token        true if it calls the Kubernetes API
  single       true if two instances must never run at the same time
  grace        seconds to finish open requests
  google       true to mount the access to Vertex AI
  files        true if it serves files on a second port
*/}}
{{- define "allein.component" -}}
{{- $root := .root }}
{{- $v := $root.Values }}
{{- $labels := dict "root" $root "component" .role }}
{{- $google := and .google (eq $v.model.provider "vertex") $v.model.vertex.workloadIdentityProvider }}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "allein.fullname" $root }}-{{ .role }}
  namespace: {{ $root.Release.Namespace }}
  labels: {{ include "allein.labels" $labels | nindent 4 }}
spec:
  replicas: {{ if hasKey .values "replicas" }}{{ .values.replicas }}{{ else }}1{{ end }}
  {{- if .single }}
  strategy: {type: Recreate}
  {{- end }}
  selector:
    matchLabels: {{ include "allein.selectorLabels" $labels | nindent 6 }}
  template:
    metadata:
      labels: {{ include "allein.labels" $labels | nindent 8 }}
      annotations:
        checksum/config: {{ include "allein.config" $root | sha256sum }}
    spec:
      serviceAccountName: {{ include "allein.fullname" $root }}{{ with .account }}-{{ . }}{{ end }}
      automountServiceAccountToken: {{ .token | default false }}
      terminationGracePeriodSeconds: {{ .grace | default 30 }}
      securityContext: {{ include "allein.podSecurity" $root | nindent 8 }}
      {{- include "allein.pullSecrets" $root | nindent 6 }}
      containers:
        - name: {{ .role }}
          image: {{ include "allein.image" (dict "root" $root "name" "allein") }}
          imagePullPolicy: {{ $v.image.pullPolicy }}
          args: [{{ .role }}]
          env:
            {{- include "allein.credentials" . | nindent 12 }}
            {{- if $google }}
            - {name: GOOGLE_APPLICATION_CREDENTIALS, value: /etc/google/credentials.json}
            {{- end }}
            {{- with $v.extraEnv }}{{ toYaml . | nindent 12 }}{{ end }}
          ports:
            - {name: http, containerPort: 8080}
            {{- if .files }}
            - {name: files, containerPort: 8081}
            {{- end }}
          readinessProbe:
            httpGet: {path: /readyz, port: http}
            periodSeconds: 5
          livenessProbe:
            httpGet: {path: /livez, port: http}
            initialDelaySeconds: 10
            periodSeconds: 20
          resources: {{ toYaml .values.resources | nindent 12 }}
          securityContext: {{ include "allein.containerSecurity" $root | nindent 12 }}
          volumeMounts:
            - {name: config, mountPath: /etc/allein, readOnly: true}
            {{- if $google }}
            - {name: google, mountPath: /etc/google, readOnly: true}
            - {name: google-token, mountPath: /var/run/service-account, readOnly: true}
            {{- end }}
            {{- with $v.extraVolumeMounts }}{{ toYaml . | nindent 12 }}{{ end }}
      volumes:
        - name: config
          configMap: {name: {{ include "allein.fullname" $root }}}
        {{- if $google }}
        - name: google
          configMap: {name: {{ include "allein.fullname" $root }}-google}
        - name: google-token
          projected:
            sources:
              - serviceAccountToken:
                  path: token
                  expirationSeconds: 3600
                  audience: https://iam.googleapis.com/{{ $v.model.vertex.workloadIdentityProvider }}
        {{- end }}
        {{- with $v.extraVolumes }}{{ toYaml . | nindent 8 }}{{ end }}
      {{- include "allein.placement" $root | nindent 6 }}
      {{- if not .single }}
      {{- include "allein.spread" $labels | nindent 6 }}
---
{{ include "allein.disruptionBudget" $labels }}
      {{- end }}
{{- end }}

{{- define "allein.service" -}}
{{- $labels := dict "root" .root "component" .role }}
apiVersion: v1
kind: Service
metadata:
  name: {{ include "allein.fullname" .root }}-{{ .role }}
  namespace: {{ .root.Release.Namespace }}
  labels: {{ include "allein.labels" $labels | nindent 4 }}
spec:
  selector: {{ include "allein.selectorLabels" $labels | nindent 4 }}
  ports:
    - {name: http, port: {{ .port | default 8080 }}, targetPort: http}
    {{- if .files }}
    - {name: files, port: 8081, targetPort: files}
    {{- end }}
{{- end }}
