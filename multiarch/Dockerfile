FROM busybox:1.37

# IMAGE_TYPE makes each published tag a distinct image index, so signatures
# and attestations on one tag never apply to another tag.
ARG IMAGE_TYPE=unsigned
ARG TARGETPLATFORM
RUN echo "test-images/multiarch type=${IMAGE_TYPE} platform=${TARGETPLATFORM}" > /etc/test-image

CMD ["cat", "/etc/test-image"]
