//nolint:goconst // keep connection-secret expectations independent of production constants
package config

import (
	"bytes"
	"encoding/base64"
	"errors"
	"io"
	"os"
	"reflect"
	"strconv"
	"testing"
	"text/template"

	ujresource "github.com/crossplane/upjet/v2/pkg/resource"
	corev1 "k8s.io/api/core/v1"
	k8syaml "k8s.io/apimachinery/pkg/util/yaml"
	"sigs.k8s.io/yaml"

	dbaasv1alpha1 "github.com/exoscale/provider-exoscale/apis/namespaced/dbaas/v1alpha1"
)

func TestDBAASApplicationComposition(t *testing.T) {
	t.Parallel()

	content, err := os.ReadFile("../examples/namespaced/dbaas/composition/composition.yaml")
	if err != nil {
		t.Fatal(err)
	}
	var composition struct {
		Spec struct {
			Pipeline []struct {
				Input struct {
					Inline struct {
						Template string `json:"template"`
					} `json:"inline"`
				} `json:"input"`
			} `json:"pipeline"`
		} `json:"spec"`
	}
	if err := yaml.Unmarshal(content, &composition); err != nil {
		t.Fatal(err)
	}
	tmpl, err := template.New("composition").Funcs(template.FuncMap{
		"quote": strconv.Quote,
		"b64enc": func(s string) string {
			return base64.StdEncoding.EncodeToString([]byte(s))
		},
		"b64dec": func(s string) (string, error) {
			decoded, err := base64.StdEncoding.DecodeString(s)
			return string(decoded), err
		},
	}).Parse(composition.Spec.Pipeline[0].Input.Inline.Template)
	if err != nil {
		t.Fatal(err)
	}

	provider := GetProviderNamespaced()
	for _, state := range []string{"initial", "missing password", "ready"} {
		t.Run(state, func(t *testing.T) {
			var observed map[string]any
			if state != "initial" {
				observed = map[string]any{}
			}
			for _, source := range []struct {
				name       string
				resource   ujresource.Terraformed
				attributes map[string]any
			}{
				{
					name:     "service",
					resource: &dbaasv1alpha1.DBAASService{},
					attributes: map[string]any{
						"type": "pg", "ca_certificate": "certificate",
						"uri": "postgres://database.example:21699/defaultdb?sslmode=require",
						"pg":  map[string]any{"admin_username": "administrator", "admin_password": "admin-secret"},
					},
				},
				{
					name:       "user",
					resource:   &dbaasv1alpha1.DBAASUserPG{},
					attributes: map[string]any{"username": "application", "password": "p@ss&word+ space=?#"},
				},
				{
					name:       "database",
					resource:   &dbaasv1alpha1.DBAASDatabasePG{},
					attributes: map[string]any{"database_name": "application"},
				},
			} {
				details, err := ujresource.GetConnectionDetails(source.attributes, source.resource, provider.Resources[source.resource.GetTerraformResourceType()])
				if err != nil {
					t.Fatal(err)
				}
				encoded := map[string]string{}
				for key, value := range details {
					encoded[key] = base64.StdEncoding.EncodeToString(value)
				}
				if state == "missing password" && source.name == "user" {
					delete(encoded, "password")
				}
				if state != "initial" {
					observed[source.name] = map[string]any{"connectionDetails": encoded}
				}
			}

			var rendered bytes.Buffer
			if err := tmpl.Execute(&rendered, map[string]any{"observed": map[string]any{
				"resources": observed,
				"composite": map[string]any{"resource": map[string]any{
					"metadata": map[string]any{"name": "application-postgres"},
					"spec":     map[string]any{"zone": "ch-gva-2", "username": "application", "databaseName": "application"},
				}},
			}}); err != nil {
				t.Fatal(err)
			}
			decoder := k8syaml.NewYAMLOrJSONDecoder(&rendered, 4096)
			var secrets []corev1.Secret
			for {
				var resource corev1.Secret
				if err := decoder.Decode(&resource); errors.Is(err, io.EOF) {
					break
				} else if err != nil {
					t.Fatal(err)
				}
				if resource.Kind == "Secret" {
					secrets = append(secrets, resource)
				}
			}
			if len(secrets) != 1 || secrets[0].Name != "application-postgres-connection" {
				t.Fatalf("expected one application Secret, got %v", secrets)
			}
			if state != "ready" {
				if len(secrets[0].Data) != 0 || secrets[0].Annotations["gotemplating.fn.crossplane.io/ready"] != "False" {
					t.Fatal("published an incomplete application Secret as ready")
				}
				return
			}
			if secrets[0].Annotations["gotemplating.fn.crossplane.io/ready"] != "True" {
				t.Fatal("complete application Secret is not ready")
			}
			want := map[string][]byte{
				"endpoint": []byte("database.example"), "host": []byte("database.example"),
				"port": []byte("21699"), "clusterCA": []byte("certificate"),
				"dbname": []byte("application"), "username": []byte("application"),
				"password": []byte("p@ss&word+ space=?#"),
				"uri":      []byte("postgresql://database.example:21699/application?sslmode=require"),
				"jdbc-uri": []byte("jdbc:postgresql://database.example:21699/application?password=p%40ss%26word%2B+space%3D%3F%23&sslmode=require&user=application"),
			}
			if !reflect.DeepEqual(secrets[0].Data, want) {
				t.Fatalf("got application details %#v, want %#v", secrets[0].Data, want)
			}
		})
	}
}
