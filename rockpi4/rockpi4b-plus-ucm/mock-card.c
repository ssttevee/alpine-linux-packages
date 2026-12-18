/* Test only: ALSA control ioctls on a regular file in an isolated container.
 * Keep alsaucm, card lookup, UCM parsing and cset handling real. */
#include <sys/ioctl.h>
#include <sound/asound.h>
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int ioctl(int fd, int request, ...)
{
	va_list ap;
	va_start(ap, request);
	void *arg = va_arg(ap, void *);
	va_end(ap);
	switch ((unsigned)request) {
	case SNDRV_CTL_IOCTL_PVERSION:
		*(int *)arg = SNDRV_CTL_VERSION;
		return 0;
	case SNDRV_CTL_IOCTL_CARD_INFO: {
		struct snd_ctl_card_info *c = arg;
		memset(c, 0, sizeof(*c));
		c->card = 2;
		strcpy((char *)c->id, "Analog");
		strcpy((char *)c->name, "Analog");
		strcpy((char *)c->driver, "Analog");
		snprintf((char *)c->longname, sizeof(c->longname), "%s", getenv("MODEL"));
		return 0;
	}
	case SNDRV_CTL_IOCTL_ELEM_INFO: {
		struct snd_ctl_elem_info *e = arg;
		int sw = strstr((char *)e->id.name, "Switch") != NULL;
		e->type = sw ? SNDRV_CTL_ELEM_TYPE_BOOLEAN : SNDRV_CTL_ELEM_TYPE_INTEGER;
		e->count = sw ? 1 : 2;
		e->access = SNDRV_CTL_ELEM_ACCESS_READWRITE;
		e->value.integer.min = 0;
		e->value.integer.max = sw ? 1 : 192;
		return 0;
	}
	case SNDRV_CTL_IOCTL_ELEM_READ:
		return 0;
	case SNDRV_CTL_IOCTL_ELEM_WRITE: {
		struct snd_ctl_elem_value *v = arg;
		printf("%s %ld,%ld\n", v->id.name, v->value.integer.value[0], v->value.integer.value[1]);
		return 0;
	}
	default:
		errno = ENOTTY;
		return -1;
	}
}
