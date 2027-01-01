{{/*
SPDX-License-Identifier: EUPL-1.2
*/}}

{{- define "alvenia.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Cut at 50 characters: the longest suffix, -migrate-post, must fit in the 63 of a label. */}}
{{- define "alvenia.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 50 | trimSuffix "-" }}
{{- else if contains (include "alvenia.name" .) .Release.Name }}
{{- .Release.Name | trunc 50 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name (include "alvenia.name" .) | trunc 50 | trimSuffix "-" }}
{{- end }}
{{- end }}

{{- define "alvenia.selectorLabels" -}}
app.kubernetes.io/name: {{ include "alvenia.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "alvenia.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{ include "alvenia.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "alvenia.image" -}}
{{ .Values.image.repository }}:{{ .Values.image.tag | default .Chart.AppVersion }}
{{- end }}

{{- define "alvenia.claimName" -}}
{{ .Values.persistence.existingClaim | default (include "alvenia.fullname" .) }}
{{- end }}

{{/* True when the blob volume mounts on one node only, which every pod must then share. */}}
{{- define "alvenia.singleNode" -}}
{{- if and .Values.persistence.enabled (eq .Values.persistence.accessMode "ReadWriteOnce") }}true{{ end }}
{{- end }}

{{/* The Secret holding the connection string given in the values. */}}
{{- define "alvenia.databaseSecretName" -}}
{{ include "alvenia.fullname" . }}-database
{{- end }}

{{- define "alvenia.databaseSecret" -}}
type: Opaque
stringData:
  url: {{ required "set database.existingSecret or database.url" .Values.database.url | quote }}
{{- end }}

{{/*
What every command of the binary reads. Takes root and databaseSecret: the Job running before the release exists
reads its own copy of the Secret the chart creates.
*/}}
{{- define "alvenia.commonEnv" -}}
- name: ALVENIA_DATABASE_URL
  valueFrom:
    secretKeyRef:
      {{- if .root.Values.database.existingSecret }}
      name: {{ .root.Values.database.existingSecret }}
      key: {{ .root.Values.database.existingSecretKey }}
      {{- else }}
      name: {{ .databaseSecret }}
      key: url
      {{- end }}
{{- end }}

{{- define "alvenia.podSpec" -}}
automountServiceAccountToken: false
enableServiceLinks: false
{{- with .Values.imagePullSecrets }}
imagePullSecrets:
  {{- toYaml . | nindent 2 }}
{{- end }}
securityContext:
  {{- toYaml .Values.podSecurityContext | nindent 2 }}
{{- with .Values.nodeSelector }}
nodeSelector:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.tolerations }}
tolerations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}

{{- define "alvenia.keysVolume" -}}
- name: keys
  secret:
    secretName: {{ required "set keys.existingSecret: the README says how to create the Secret" .Values.keys.existingSecret }}
    defaultMode: 0440
{{- end }}

{{/*
The affinity given in the values, over the default one: a single-node volume requires every pod on one node, otherwise
the serve pods prefer a node each. Takes root and component.
*/}}
{{- define "alvenia.affinity" -}}
{{- $affinity := dict }}
{{- $labels := include "alvenia.selectorLabels" .root | fromYaml }}
{{- if include "alvenia.singleNode" .root }}
{{- $term := dict "topologyKey" "kubernetes.io/hostname" "labelSelector" (dict "matchLabels" $labels "matchExpressions" (list (dict "key" "app.kubernetes.io/component" "operator" "In" "values" (list "serve" "worker")))) }}
{{- $affinity = dict "podAffinity" (dict "requiredDuringSchedulingIgnoredDuringExecution" (list $term)) }}
{{- else if eq .component "serve" }}
{{- $term := dict "topologyKey" "kubernetes.io/hostname" "labelSelector" (dict "matchLabels" (set $labels "app.kubernetes.io/component" "serve")) }}
{{- $affinity = dict "podAntiAffinity" (dict "preferredDuringSchedulingIgnoredDuringExecution" (list (dict "weight" 100 "podAffinityTerm" $term))) }}
{{- end }}
{{- with mustMergeOverwrite $affinity (deepCopy .root.Values.affinity) }}
{{- toYaml . }}
{{- end }}
{{- end }}

{{/* The Deployment of a long-running command. Takes root, component, and the env and replicas of its own. */}}
{{- define "alvenia.deployment" -}}
{{- $root := .root }}
{{- $values := index $root.Values .component }}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "alvenia.fullname" $root }}-{{ .component }}
  labels:
    {{- include "alvenia.labels" $root | nindent 4 }}
    app.kubernetes.io/component: {{ .component }}
spec:
  {{- if not (kindIs "invalid" .replicas) }}
  replicas: {{ .replicas }}
  {{- end }}
  {{- if include "alvenia.singleNode" $root }}
  # The volume mounts on one node: a new pod started on another would wait for it forever.
  strategy:
    type: Recreate
  {{- end }}
  selector:
    matchLabels:
      {{- include "alvenia.selectorLabels" $root | nindent 6 }}
      app.kubernetes.io/component: {{ .component }}
  template:
    metadata:
      labels:
        {{- include "alvenia.selectorLabels" $root | nindent 8 }}
        app.kubernetes.io/component: {{ .component }}
      {{- if or $root.Values.podAnnotations (not $root.Values.database.existingSecret) }}
      annotations:
        {{- if not $root.Values.database.existingSecret }}
        checksum/database: {{ include "alvenia.databaseSecret" $root | sha256sum }}
        {{- end }}
        {{- with $root.Values.podAnnotations }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
      {{- end }}
    spec:
      {{- include "alvenia.podSpec" $root | nindent 6 }}
      {{- with include "alvenia.affinity" (dict "root" $root "component" .component) }}
      affinity:
        {{- . | nindent 8 }}
      {{- end }}
      # The open requests have 30 seconds to end, after the sleep that lets the load balancers forget the pod.
      terminationGracePeriodSeconds: 45
      containers:
        - name: {{ .component }}
          image: {{ include "alvenia.image" $root | quote }}
          imagePullPolicy: {{ $root.Values.image.pullPolicy }}
          args: [{{ .component }}]
          env:
            {{- include "alvenia.commonEnv" (dict "root" $root "databaseSecret" (include "alvenia.databaseSecretName" $root)) | nindent 12 }}
            {{- toYaml .env | nindent 12 }}
            {{- with $root.Values.extraEnv }}
            {{- toYaml . | nindent 12 }}
            {{- end }}
          ports:
            - name: http
              containerPort: 8081
          startupProbe:
            httpGet:
              path: /healthz
              port: http
            periodSeconds: 2
            failureThreshold: 60
          readinessProbe:
            httpGet:
              path: /healthz
              port: http
          livenessProbe:
            httpGet:
              path: /healthz
              port: http
            timeoutSeconds: 5
          lifecycle:
            preStop:
              sleep:
                seconds: 5
          securityContext:
            {{- toYaml $root.Values.securityContext | nindent 12 }}
          resources:
            {{- toYaml $values.resources | nindent 12 }}
          volumeMounts:
            - name: keys
              mountPath: /etc/alvenia/keys
              readOnly: true
            # Uploads and proxied downloads are written here while they are checked.
            - name: tmp
              mountPath: /tmp
            {{- if $root.Values.persistence.enabled }}
            - name: blobs
              mountPath: /data/blobs
            {{- end }}
      volumes:
        {{- include "alvenia.keysVolume" $root | nindent 8 }}
        - name: tmp
          {{- $tmp := $values.tmp | default dict }}
          {{- if $tmp.volume }}
          {{- toYaml $tmp.volume | nindent 10 }}
          {{- else if $tmp.sizeLimit }}
          emptyDir:
            sizeLimit: {{ $tmp.sizeLimit }}
          {{- else }}
          emptyDir: {}
          {{- end }}
        {{- if $root.Values.persistence.enabled }}
        - name: blobs
          persistentVolumeClaim:
            claimName: {{ include "alvenia.claimName" $root }}
        {{- end }}
{{- end }}

{{/*
A Job run as a hook. Takes root, name, args, hook, weight, backoffLimit, databaseSecret, and adminPassword to mount the
password of the administrator.
*/}}
{{- define "alvenia.hookJob" -}}
{{- $root := .root }}
apiVersion: batch/v1
kind: Job
metadata:
  name: {{ include "alvenia.fullname" $root }}-{{ .name }}
  labels:
    {{- include "alvenia.labels" $root | nindent 4 }}
    app.kubernetes.io/component: {{ .name }}
  annotations:
    helm.sh/hook: {{ .hook }}
    helm.sh/hook-weight: {{ .weight | quote }}
    helm.sh/hook-delete-policy: before-hook-creation,hook-succeeded
spec:
  backoffLimit: {{ .backoffLimit }}
  template:
    metadata:
      labels:
        {{- include "alvenia.selectorLabels" $root | nindent 8 }}
        app.kubernetes.io/component: {{ .name }}
    spec:
      restartPolicy: Never
      {{- include "alvenia.podSpec" $root | nindent 6 }}
      {{- with $root.Values.affinity }}
      affinity:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      containers:
        - name: {{ .name }}
          image: {{ include "alvenia.image" $root | quote }}
          imagePullPolicy: {{ $root.Values.image.pullPolicy }}
          args: {{ toJson .args }}
          env:
            {{- include "alvenia.commonEnv" . | nindent 12 }}
          securityContext:
            {{- toYaml $root.Values.securityContext | nindent 12 }}
          resources:
            {{- toYaml $root.Values.migrations.resources | nindent 12 }}
          volumeMounts:
            - name: keys
              mountPath: /etc/alvenia/keys
              readOnly: true
            {{- if .adminPassword }}
            - name: admin
              mountPath: /etc/alvenia/admin
              readOnly: true
            {{- end }}
      volumes:
        {{- include "alvenia.keysVolume" $root | nindent 8 }}
        {{- if .adminPassword }}
        - name: admin
          secret:
            secretName: {{ $root.Values.admin.existingSecret }}
            items:
              - key: {{ $root.Values.admin.existingSecretKey }}
                path: password
            defaultMode: 0440
        {{- end }}
{{- end }}
