idf_component_register(SRCS "main.c" "nac_builder.c"
                       INCLUDE_DIRS "."
                       REQUIRES nvs_flash esp_wifi esp_netif esp_event
                                esp_http_server lwip app_update spi_flash
                       EMBED_TXTFILES "www/index.html"
                       EMBED_FILES "nac-ssh.tar")

# Fleet preset (compile-time defaults): NAC_PRESET=0 aio2, 1 wave1,
# 2 default - see the preset block in main.c. Set in the environment
# before idf.py build (tools/build_presets.cmd builds all three).
if(DEFINED ENV{NAC_PRESET})
    target_compile_definitions(${COMPONENT_LIB} PRIVATE NAC_PRESET=$ENV{NAC_PRESET})
endif()
